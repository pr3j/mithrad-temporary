import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import '../vault/models/entry.dart';
import '../vault/models/tier.dart';

class StrengthDist {
  final int veryWeak;
  final int weak;
  final int fair;
  final int strong;
  final int excellent;
  final int total;

  const StrengthDist({
    this.veryWeak = 0, this.weak = 0, this.fair = 0,
    this.strong = 0, this.excellent = 0, this.total = 0,
  });
}

class ReusedGroup {
  final List<String> entryIds;
  final List<String> entryTitles;

  const ReusedGroup({required this.entryIds, required this.entryTitles});
}

class ExpiryDist {
  final int expired;
  final int expiringSoon;
  final int healthy;
  final int untracked;

  const ExpiryDist({
    this.expired = 0, this.expiringSoon = 0,
    this.healthy = 0, this.untracked = 0,
  });
}

class BreachDist {
  final int breached;
  final int clean;
  final int unchecked;

  const BreachDist({this.breached = 0, this.clean = 0, this.unchecked = 0});
}

class SecurityReport {
  final int totalEntries;
  final int weakPasswords;
  final int reusedPasswords;
  final int compromisedPasswords;
  final int expiredPasswords;
  final int entriesWithout2fa;
  final int totalBreachChecks;
  final int entriesWithAttachments;
  final double overallScore;
  final List<BreachEntry> breaches;
  final Map<Tier, int> entriesByTier;
  final Map<EntryKind, int> entriesByKind;
  final StrengthDist strengthDist;
  final List<ReusedGroup> reusedGroups;
  final List<String> recommendations;
  final ExpiryDist expiryDist;
  final BreachDist breachDist;

  const SecurityReport({
    this.totalEntries = 0,
    this.weakPasswords = 0,
    this.reusedPasswords = 0,
    this.compromisedPasswords = 0,
    this.expiredPasswords = 0,
    this.entriesWithout2fa = 0,
    this.totalBreachChecks = 0,
    this.entriesWithAttachments = 0,
    this.overallScore = 0,
    this.breaches = const [],
    this.entriesByTier = const {},
    this.entriesByKind = const {},
    this.strengthDist = const StrengthDist(),
    this.reusedGroups = const [],
    this.recommendations = const [],
    this.expiryDist = const ExpiryDist(),
    this.breachDist = const BreachDist(),
  });
}

class BreachEntry {
  final String entryId;
  final String title;
  final String username;
  final String breachSource;

  const BreachEntry({
    required this.entryId,
    required this.title,
    required this.username,
    this.breachSource = 'Local HIBP',
  });
}

/// IMPORTANT, easy to get wrong (it nearly produced a false alarm while
/// auditing this file): despite the field being named `ciphertext`,
/// Entry.password/.totpSecret are NOT independently AES-GCM-encrypted
/// per field -- see VaultProvider.saveToDisk (vault/providers/
/// vault_provider.dart), which encrypts the ENTIRE vault as one JSON
/// blob under a single nonce+ciphertext. The per-entry `EncryptedBlob`
/// wrapper's `nonce`/`ciphertext` fields are vestigial from an
/// apparently-abandoned per-field-crypto design; in the CURRENT
/// architecture `ciphertext` just holds the field's raw UTF-16 code
/// units (see entry_form_screen.dart's `String.fromCharCodes(entry.
/// password.ciphertext)` / `.codeUnits` round-trip). That means it's
/// actually safe and correct to read it as plaintext here -- but it's
/// exactly why the strength/reuse logic below must decode it to a
/// String and reason about actual characters, not just treat the byte
/// list as opaque ciphertext bytes the way this function used to.
String _passwordString(Entry entry) => String.fromCharCodes(entry.password.ciphertext);

/// True if `entry`'s kind has a real, meaningful password/passphrase
/// field worth strength/reuse analysis at all -- mirrors Rust's kind
/// filter in analytics::build_report (src-tauri/src/analytics/mod.rs)
/// exactly, including the CreditCard reasoning: `entry.password` there
/// holds a CVV, issuer-assigned and not user-chosen, so "weak, consider
/// regenerating" is inapplicable advice and two cards sharing a CVV is
/// coincidence, not a real reuse signal. Identity/SecureNote/Folder have
/// no password field at all in the UI (see entry_form_screen.dart's
/// `_kindMeta`, `showPassword: false` for all three) — scoring them
/// would just flag every one of them as an identical "very weak, reused"
/// password, which is exactly the false-signal bug this filter exists
/// to prevent.
bool _isPasswordBearingKind(EntryKind kind) {
  switch (kind) {
    case EntryKind.identity:
    case EntryKind.secureNote:
    case EntryKind.folder:
    case EntryKind.creditCard:
      return false;
    case EntryKind.login:
    case EntryKind.sshKey:
      return true;
  }
}

/// Character-class-based entropy estimate, mirroring Rust's
/// analytics::estimate_entropy_bits (src-tauri/src/analytics/mod.rs)
/// field for field, including its diceware multi-word bonus and its use
/// of character count rather than raw code-unit count (so a handful of
/// non-BMP characters, which Dart represents as surrogate PAIRS in
/// `.codeUnits`/`.length`, don't inflate the estimate the same way raw
/// UTF-8 byte length used to on the Rust side before that was fixed).
/// Deliberately NOT a byte/code-unit-length bucket the way this file's
/// old `_estimateStrength` was -- length alone can't tell an 8-character
/// dictionary word from an 8-character fully-random string, and those
/// differ by a real, meaningful number of entropy bits.
///
/// One acknowledged, minor cross-platform approximation: the diceware
/// word-character gate below uses a Unicode letter/number regex
/// (`\p{L}`/`\p{N}`) as Dart's nearest equivalent to Rust's
/// `char::is_alphanumeric()` -- close for the realistic input space
/// (passwords/passphrases), but not a claim of byte-for-byte identical
/// Unicode-category behavior between the two languages' standard
/// libraries in every possible edge case.
double _estimateEntropyBits(String password) {
  if (password.isEmpty) return 0.0;

  bool isAsciiLower(int r) => r >= 0x61 && r <= 0x7A;
  bool isAsciiUpper(int r) => r >= 0x41 && r <= 0x5A;
  bool isAsciiDigit(int r) => r >= 0x30 && r <= 0x39;
  bool isAsciiAlnum(int r) => isAsciiLower(r) || isAsciiUpper(r) || isAsciiDigit(r);

  final runes = password.runes.toList();
  final hasLower = runes.any(isAsciiLower);
  final hasUpper = runes.any(isAsciiUpper);
  final hasDigit = runes.any(isAsciiDigit);
  final hasSymbol = runes.any((r) => !isAsciiAlnum(r)); // matches Rust: !is_ascii_alphanumeric()

  double charsetSize = 0;
  if (hasLower) charsetSize += 26;
  if (hasUpper) charsetSize += 26;
  if (hasDigit) charsetSize += 10;
  if (hasSymbol) charsetSize += 33;
  if (charsetSize == 0) charsetSize = 1;

  // Diceware-style: multiple whole words separated by spaces/hyphens/
  // underscores get a per-word entropy bump (EFF list ~12.9 bits/word),
  // same threshold and weight as Rust.
  final wordLike = password.split(RegExp(r'[ \-_]')).length;
  final wordCharPattern = RegExp(r'^[\p{L}\p{N}]$', unicode: true);
  final onlyWordChars = runes.every((r) {
    final ch = String.fromCharCode(r);
    return wordCharPattern.hasMatch(ch) || ch == ' ' || ch == '-' || ch == '_';
  });
  if (wordLike >= 3 && onlyWordChars) {
    return wordLike * 12.9;
  }

  return (math.log(charsetSize) / math.ln2) * runes.length;
}

class SecurityProvider extends ChangeNotifier {
  SecurityReport _report = const SecurityReport();
  bool _isAnalyzing = false;

  SecurityReport get report => _report;
  bool get isAnalyzing => _isAnalyzing;

  Future<void> analyze(List<Entry> entries) async {
    _isAnalyzing = true;
    notifyListeners();

    await Future.delayed(const Duration(milliseconds: 100));

    final passwordSet = <String, List<Entry>>{};
    int weak = 0;
    int weakWeighted = 0; // very_weak counted twice, matching Rust's weak_ratio numerator
    int reused = 0;
    int compromised = 0;
    int expired = 0;
    int no2fa = 0;
    int breachChecks = 0;
    int withAttachments = 0;
    final breaches = <BreachEntry>[];
    final byTier = <Tier, int>{};
    final byKind = <EntryKind, int>{};
    final strengthDist = {0: 0, 1: 0, 2: 0, 3: 0, 4: 0};
    int scoreableTotal = 0; // password-bearing kind AND a non-empty value — see _isPasswordBearingKind
    int expExpired = 0, expSoon = 0, expHealthy = 0, expUntracked = 0;
    int brBreached = 0, brClean = 0, brUnchecked = 0;

    for (final entry in entries) {
      byTier[entry.tier] = (byTier[entry.tier] ?? 0) + 1;
      byKind[entry.entryKind] = (byKind[entry.entryKind] ?? 0) + 1;

      // Whether THIS entry belongs in the scoreable set at all -- kind-
      // bearing a real password AND that password actually being set
      // (see _isPasswordBearingKind's doc comment). Computed once and
      // reused below for expiry/2FA/breach counting too, not just
      // strength/reuse -- mirroring Rust's build_report (analytics/
      // mod.rs), which applies its OWN password_bearing filter to expiry
      // and breach summaries as well, with the identical reasoning:
      // password rotation and breach-checking are specifically about the
      // PASSWORD, so counting them for entries that don't have one is
      // exactly the same false-signal shape as scoring their strength
      // would have been.
      final isScoreable = _isPasswordBearingKind(entry.entryKind);
      final pwStr = isScoreable ? _passwordString(entry) : '';
      final hasScoreableValue = isScoreable && pwStr.isNotEmpty;

      if (hasScoreableValue) {
        scoreableTotal++;

        final bits = _estimateEntropyBits(pwStr);
        if (bits < 28) {
          strengthDist[0] = strengthDist[0]! + 1;
          weak++;
          weakWeighted += 2; // matches Rust: very_weak counts double toward the weak ratio
        } else if (bits < 36) {
          strengthDist[1] = strengthDist[1]! + 1;
          weak++;
          weakWeighted += 1;
        } else if (bits < 60) {
          strengthDist[2] = strengthDist[2]! + 1;
        } else if (bits < 128) {
          strengthDist[3] = strengthDist[3]! + 1;
        } else {
          strengthDist[4] = strengthDist[4]! + 1;
        }

        // Group by the actual plaintext string, not a hash of it —
        // avoids a hash-collision false positive, and there's no
        // performance reason to hash first for a single vault's
        // entry count (matches Rust's HashMap<&str, Vec<&Entry>>,
        // which also groups by the string directly).
        passwordSet.putIfAbsent(pwStr, () => []).add(entry);

        if (entry.expiryDays != null && entry.passwordChangedAt > 0) {
          final age = (DateTime.now().millisecondsSinceEpoch ~/ 1000) - entry.passwordChangedAt;
          if (age > entry.expiryDays! * 86400) {
            expired++;
            expExpired++;
          } else if (age > (entry.expiryDays! - 7) * 86400) {
            expSoon++;
          } else {
            expHealthy++;
          }
        } else if (entry.expiryDays != null) {
          expHealthy++;
        } else {
          expUntracked++;
        }

        if (!entry.hasTotp) no2fa++;

        if (entry.breachCheckedAt != null) {
          breachChecks++;
          if (entry.breachStatus == true) {
            compromised++;
            brBreached++;
            breaches.add(BreachEntry(
              entryId: entry.id, title: entry.title, username: entry.username,
            ));
          } else {
            brClean++;
          }
        } else {
          brUnchecked++;
        }
      }

      // Attachments are valid on any entry kind (a photo on an Identity
      // or a scan on a SecureNote are completely normal), so this one
      // deliberately stays UNSCOPED — counting it only for scoreable
      // entries would be a new, invented restriction, not a fix.
      if (entry.attachments.isNotEmpty) withAttachments++;
    }

    final reusedGroups = <ReusedGroup>[];
    int reusedExtras = 0; // sum of (group.length - 1) -- what the score penalizes, matching Rust's reused_count
    for (final group in passwordSet.values) {
      if (group.length > 1) {
        reused += group.length; // every member -- what the recommendation TEXT reports, matching Rust's total_reused
        reusedExtras += group.length - 1;
        reusedGroups.add(ReusedGroup(
          entryIds: group.map((e) => e.id).toList(),
          entryTitles: group.map((e) => e.title).toList(),
        ));
      }
    }

    final score = _calculateScore(
      scoreableTotal: scoreableTotal, weakWeighted: weakWeighted, reusedExtras: reusedExtras,
      compromised: compromised, expired: expired,
      withBreachCheck: breachChecks,
    );

    final recommendations = _buildRecommendations(
      total: entries.length, scoreableTotal: scoreableTotal, weak: weak, reused: reused,
      compromised: compromised, no2fa: no2fa, brUnchecked: brUnchecked,
      expired: expired, strengthDist: strengthDist,
    );

    _report = SecurityReport(
      totalEntries: entries.length,
      weakPasswords: weak,
      reusedPasswords: reused,
      compromisedPasswords: compromised,
      expiredPasswords: expired,
      entriesWithout2fa: no2fa,
      totalBreachChecks: breachChecks,
      entriesWithAttachments: withAttachments,
      overallScore: score,
      breaches: breaches,
      entriesByTier: byTier,
      entriesByKind: byKind,
      strengthDist: StrengthDist(
        veryWeak: strengthDist[0]!, weak: strengthDist[1]!,
        fair: strengthDist[2]!, strong: strengthDist[3]!,
        excellent: strengthDist[4]!, total: scoreableTotal,
      ),
      reusedGroups: reusedGroups,
      recommendations: recommendations,
      expiryDist: ExpiryDist(
        expired: expExpired, expiringSoon: expSoon,
        healthy: expHealthy, untracked: expUntracked,
      ),
      breachDist: BreachDist(
        breached: brBreached, clean: brClean, unchecked: brUnchecked,
      ),
    );

    _isAnalyzing = false;
    notifyListeners();
  }

  List<String> _buildRecommendations({
    required int total, required int scoreableTotal, required int weak, required int reused,
    required int compromised, required int no2fa,
    required int brUnchecked, required int expired,
    required Map<int, int> strengthDist,
  }) {
    final recs = <String>[];
    if (total == 0) return recs;
    if (compromised > 0) {
      recs.add('$compromised compromised password${compromised > 1 ? 's' : ''} found. Change immediately.');
    }
    if (weak > 0) {
      recs.add('$weak weak password${weak > 1 ? 's' : ''} detected. Use the password generator for stronger alternatives.');
    }
    if (reused > 0) {
      recs.add('$reused reused password${reused > 1 ? 's' : ''} found. Unique passwords reduce breach impact.');
    }
    if (expired > 0) {
      recs.add('$expired password${expired > 1 ? 's' : ''} past expiry date. Schedule a rotation.');
    }
    // Kept as an informational recommendation even though 2FA no longer
    // factors into the SCORE (see _calculateScore's doc comment) --
    // Rust has no equivalent concept here at all, but that's a case
    // where Flutter has a genuinely useful feature Rust simply doesn't,
    // not a bug to remove for parity's sake. Denominator/counting scope
    // now matches the rest of this function (scoreableTotal, not every
    // entry) -- an unfiltered check flagged vaults full of Identity/
    // SecureNote/Folder entries as "over 50% lack 2FA" nonsensically,
    // since those kinds can never have TOTP in the first place.
    if (scoreableTotal > 0 && no2fa > scoreableTotal / 2) {
      recs.add('Over 50% of entries lack 2FA. Enable TOTP where supported.');
    }
    if (brUnchecked > 0) {
      recs.add('$brUnchecked entr${brUnchecked > 1 ? 'ies' : 'y'} never breach-checked. Run a scan.');
    }
    // Against scoreableTotal, not the whole-vault total -- see
    // _calculateScore's comment. A vault with zero password-bearing
    // entries (scoreableTotal == 0) has nothing to flag here, not a
    // divide-by-zero "100% weak".
    if (scoreableTotal > 0 && (strengthDist[0] ?? 0) + (strengthDist[1] ?? 0) > scoreableTotal / 2) {
      recs.add('Most passwords are weak or very weak. Aim for at least "Fair" strength.');
    }
    return recs;
  }

  /// Ported directly from Rust's compute_score (analytics/mod.rs),
  /// including its weights and its choice of what to normalize against
  /// -- previously this diverged in several ways that were flagged but
  /// left unresolved (see this file's git history / TODO.md): a flat
  /// per-item `compromised * 15` penalty instead of a ratio; a `no2fa`
  /// penalty term Rust's formula doesn't have at all; different weights
  /// for weak (25 vs Rust's 35) and reused (20 vs Rust's 25); and reused
  /// counted as every group member instead of "extras beyond the first"
  /// (a group of 3 entries sharing one password is 2 preventable
  /// duplicates, not 3 -- Rust's reused_count reflects that, the old
  /// Flutter count didn't). All of that is fixed here to match Rust
  /// field-for-field:
  ///   - EVERY ratio here normalizes against scoreableTotal (Rust's
  ///     `dist.total`, i.e. password_bearing.len()), not the whole
  ///     vault's entry count -- matching that build_report scopes
  ///     strength, reuse, expiry, AND breach summaries to the same
  ///     password-bearing filter, not just strength/reuse.
  ///   - weak is `weakWeighted` (very_weak entries counted twice) over
  ///     scoreableTotal, weight 35 (was 25, unweighted).
  ///   - reused is `reusedExtras` (group.length - 1 per group, i.e. only
  ///     the preventable duplicates) over scoreableTotal, weight 25 (was
  ///     20, and was counting every group member).
  ///   - compromised is now `compromised / scoreableTotal`, weight 40
  ///     (was a flat `compromised * 15` with no ratio at all -- under
  ///     the old formula, 7 compromised entries in a 1000-entry vault
  ///     zeroed the score just as hard as 7 compromised entries in a
  ///     7-entry vault, which was never a deliberate design choice, just
  ///     an unnoticed inconsistency).
  ///   - no2fa is REMOVED from the score entirely, matching Rust, which
  ///     has no such term -- 2FA availability depends entirely on
  ///     whether a given service supports TOTP at all, which isn't a
  ///     hygiene failure the way a weak/reused/expired/breached password
  ///     is, and penalizing a score for services that don't even offer
  ///     2FA was never a considered design choice on either platform.
  ///     (Still shown as an informational recommendation -- see
  ///     _buildRecommendations -- since that's a genuinely useful thing
  ///     to surface even when it shouldn't move the number.)
  ///   - expired and withBreachCheck keep their prior weights (15, +10)
  ///     -- those were never flagged as inconsistent, only their
  ///     denominator was (now scoreableTotal, matching everything else).
  double _calculateScore({
    required int scoreableTotal,
    required int weakWeighted,
    required int reusedExtras,
    required int compromised,
    required int expired,
    required int withBreachCheck,
  }) {
    if (scoreableTotal == 0) return 100; // empty scoreable set — nothing to fault, matches Rust
    double score = 100;
    score -= (weakWeighted / scoreableTotal) * 35;
    score -= (reusedExtras / scoreableTotal) * 25;
    score -= (compromised / scoreableTotal) * 40;
    score -= (expired / scoreableTotal) * 15;
    score += (withBreachCheck / scoreableTotal) * 10;
    return score.clamp(0, 100);
  }
}
