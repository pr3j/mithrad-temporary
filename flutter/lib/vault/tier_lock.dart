import 'dart:convert';
import '../crypto/crypto_service_provider.dart';
import 'models/access_policy.dart';

/// Per-tier quick-PIN hashing. This is a UI-level re-auth gate for
/// viewing a security tier's entry list — NOT an additional encryption
/// layer. Every tier is decrypted under the same master key already
/// resident in memory once the vault itself is unlocked, so a tier PIN
/// protects against someone glancing at (or grabbing) an already-unlocked
/// device, not against someone who has the vault file.
///
/// The PIN is low-entropy (4-6 digits, ~10^4-10^6 combinations), so it
/// goes through the same slow PBKDF2 path every other guessable secret in
/// this codebase uses (see recovery_layers.dart's RecoveryLayer) rather
/// than a bare salted hash — a bare salted hash of a 6-digit PIN would be
/// brute-forceable from a leaked vault file in well under a second.
class TierLock {
  /// Returns a new [TierPolicy] with [pin] hashed in, preserving every
  /// other field on [current] untouched.
  static Future<TierPolicy> hashPin({
    required TierPolicy current,
    required String pin,
  }) async {
    final crypto = CryptoServiceProvider.instance;
    final salt = crypto.generateSalt(length: 32);
    final derived = await crypto.deriveKey(password: pin, salt: salt);
    final digest = await crypto.sha256(derived);
    return current.copyWith(
      pinHash: _hex(digest),
      pinSalt: base64Encode(salt),
    );
  }

  /// Verifies [pin] against [policy]. Returns false (never throws) for a
  /// wrong PIN, corrupted policy data, or a policy with no PIN configured.
  static Future<bool> verify({
    required TierPolicy policy,
    required String pin,
  }) async {
    final hash = policy.pinHash;
    final saltStr = policy.pinSalt;
    if (hash == null || saltStr == null) return false;
    try {
      final crypto = CryptoServiceProvider.instance;
      final salt = base64Decode(saltStr);
      final derived = await crypto.deriveKey(password: pin, salt: salt);
      final digest = await crypto.sha256(derived);
      return _constantTimeEquals(_hex(digest), hash);
    } catch (_) {
      return false;
    }
  }

  static String _hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
