// src-tauri/src/analytics/mod.rs
// Security report generation: strength distribution, reuse detection,
// expiry summary, overall 0-100 security score.
//
// Operates on decrypted in-memory data only (never persisted, never logged).

use serde::Serialize;
use std::collections::HashMap;

use crate::password::gen::PasswordGenerator;
use crate::vault::entry::{Entry, EntryKind, Tier};

#[derive(Debug, Serialize)]
pub struct StrengthDistribution {
    pub very_weak: usize, // entropy < 28 bits
    pub weak: usize,      // 28-35
    pub fair: usize,      // 36-59
    pub strong: usize,    // 60-127
    pub excellent: usize, // 128+
    pub total: usize,
}

#[derive(Debug, Serialize)]
pub struct ReusedGroup {
    /// Entry IDs sharing the same password (never the password itself).
    pub entry_ids: Vec<String>,
    pub entry_titles: Vec<String>,
}

#[derive(Debug, Serialize)]
pub struct ExpirySummary {
    pub expired: usize,
    pub expiring_soon: usize, // within 7 days
    pub healthy: usize,
    pub untracked: usize,
}

#[derive(Debug, Serialize)]
pub struct SecurityReport {
    pub tier: Tier,
    pub total_entries: usize,
    pub strength_dist: StrengthDistribution,
    pub reused_groups: Vec<ReusedGroup>,
    pub weak_entry_ids: Vec<String>, // entropy < 36 bits
    pub expiry: ExpirySummary,
    /// 0-100 overall score for this tier.
    pub score: u8,
    pub recommendations: Vec<String>,
}

/// Estimate entropy in bits for a password by inferring its character classes.
/// This is a heuristic since we only see the final string, not the generator
/// options used, but it's the same approach VaultKeeper used and is good
/// enough for relative strength scoring.
pub fn estimate_entropy_bits(password: &str) -> f64 {
    if password.is_empty() {
        return 0.0;
    }

    let has_lower = password.chars().any(|c| c.is_ascii_lowercase());
    let has_upper = password.chars().any(|c| c.is_ascii_uppercase());
    let has_digit = password.chars().any(|c| c.is_ascii_digit());
    let has_symbol = password.chars().any(|c| !c.is_ascii_alphanumeric());

    let mut charset_size: f64 = 0.0;
    if has_lower {
        charset_size += 26.0;
    }
    if has_upper {
        charset_size += 26.0;
    }
    if has_digit {
        charset_size += 10.0;
    }
    if has_symbol {
        charset_size += 33.0;
    }
    if charset_size == 0.0 {
        charset_size = 1.0;
    }

    // Diceware-style: multiple whole words separated by spaces/hyphens
    // get a per-word entropy bump (EFF list ~12.9 bits/word).
    let word_like = password
        .split(|c: char| c == ' ' || c == '-' || c == '_')
        .count();
    if word_like >= 3
        && password
            .chars()
            .all(|c| c.is_alphanumeric() || " -_".contains(c))
    {
        return word_like as f64 * 12.9;
    }

    // .chars().count(), not .len(): String::len() returns UTF-8 BYTE
    // length, which over-counts any password with multi-byte characters
    // (accented letters, Cyrillic/CJK scripts, emoji) -- e.g. a 5-emoji
    // password is 5 characters but 20 bytes, which previously inflated a
    // ~25-bit (very_weak) password up to ~101 bits (strong). Character
    // count is what actually matters for guessability.
    charset_size.log2() * password.chars().count() as f64
}

pub fn classify_strength(bits: f64) -> &'static str {
    match bits {
        b if b < 28.0 => "very_weak",
        b if b < 36.0 => "weak",
        b if b < 60.0 => "fair",
        b if b < 128.0 => "strong",
        _ => "excellent",
    }
}

/// True if `entry` should be counted in password-strength/reuse analysis
/// at all. Handles the one per-entry (not per-kind) exclusion: an SshKey
/// entry with no passphrase set. Everything else that reaches this point
/// has already passed the kind-level filter in `build_report`.
fn is_scoreable_password_entry(
    entry: &Entry,
    decrypted_passwords: &HashMap<String, String>,
) -> bool {
    if entry.entry_kind == EntryKind::SshKey {
        return decrypted_passwords
            .get(&entry.id)
            .is_some_and(|pw| !pw.is_empty());
    }
    true
}

/// Build a full security report for a tier's *decrypted* entries.
/// `decrypted_passwords` maps entry_id -> plaintext password (caller decrypts
/// just-in-time and should drop this map immediately after).
///
/// Password-strength, reuse, and expiry analysis only makes sense for
/// entries that actually HAVE a meaningful password -- but the `password`
/// field on Entry is unconditional regardless of kind, so Identity
/// ("name + address + DOB + ID numbers"), SecureNote ("no credential
/// fields"), and Folder ("no secrets stored") entries all still carry an
/// empty-string password field under the hood (confirmed against
/// src/lib/entry-kinds.ts's own field-visibility metadata: all three are
/// explicitly `password: false`). Left unfiltered, every one of those
/// entries would score as entropy=0/"very_weak", get flagged for
/// password rotation via password_age_days, and get grouped into false
/// "reused password" clusters with every OTHER Identity/Note/Folder entry
/// in the vault -- actively misleading noise, not a real finding, for
/// anyone who uses these (fully supported) entry kinds.
///
/// Deliberate calls, not defaults picked to make this simpler: CreditCard
/// is excluded entirely -- its password field holds a CVV, always
/// numeric-only, whose format is set by the card issuer, not chosen by
/// the user. "Weak password, consider regenerating" is inapplicable
/// advice for a value the user can't change, and two cards sharing a CVV
/// is coincidental issuer-assigned data, not a meaningful reuse signal
/// the way sharing a chosen password is. SshKey is NOT excluded by kind
/// -- its passphrase field ("Passphrase (if any)") is a genuine
/// user-chosen secret when present, and a weak or reused one is a real
/// risk worth flagging. Instead, individual SshKey entries with an EMPTY
/// passphrase are skipped at the per-entry check below (see
/// `is_scoreable_password_entry`), since a deliberately-blank passphrase
/// is a common, unremarkable choice, not a "weak password" -- but a
/// short/guessable NON-empty one still gets scored like any other
/// password, because that genuinely is one.
pub fn build_report(
    tier: Tier,
    entries: &[Entry],
    decrypted_passwords: &HashMap<String, String>,
) -> SecurityReport {
    let total = entries.len();

    let password_bearing: Vec<&Entry> = entries
        .iter()
        .filter(|e| {
            !matches!(
                e.entry_kind,
                EntryKind::Identity
                    | EntryKind::SecureNote
                    | EntryKind::Folder
                    | EntryKind::CreditCard
            )
        })
        .filter(|e| is_scoreable_password_entry(e, decrypted_passwords))
        .collect();

    let mut dist = StrengthDistribution {
        very_weak: 0,
        weak: 0,
        fair: 0,
        strong: 0,
        excellent: 0,
        total: password_bearing.len(),
    };
    let mut weak_entry_ids = Vec::new();

    // Reuse detection: group entry IDs by password equality (constant-time
    // comparison isn't needed here, this is local analysis, not auth).
    let mut by_password: HashMap<&str, Vec<&Entry>> = HashMap::new();

    for entry in &password_bearing {
        if let Some(pw) = decrypted_passwords.get(&entry.id) {
            let bits = estimate_entropy_bits(pw);
            match classify_strength(bits) {
                "very_weak" => {
                    dist.very_weak += 1;
                    weak_entry_ids.push(entry.id.clone());
                }
                "weak" => {
                    dist.weak += 1;
                    weak_entry_ids.push(entry.id.clone());
                }
                "fair" => dist.fair += 1,
                "strong" => dist.strong += 1,
                _ => dist.excellent += 1,
            }
            by_password.entry(pw.as_str()).or_default().push(entry);
        }
    }

    let reused_groups: Vec<ReusedGroup> = by_password
        .values()
        .filter(|v| v.len() > 1)
        .map(|v| ReusedGroup {
            entry_ids: v.iter().map(|e| e.id.clone()).collect(),
            entry_titles: v.iter().map(|e| e.title.clone()).collect(),
        })
        .collect();

    // Expiry summary: same password_bearing filter, since password_age_days
    // /expiry_days are specifically about password ROTATION (see
    // Entry::days_until_expiry, keyed off password_changed_at) -- not a
    // general "review this entry" timer applicable to every kind.
    let mut expiry = ExpirySummary {
        expired: 0,
        expiring_soon: 0,
        healthy: 0,
        untracked: 0,
    };
    for entry in &password_bearing {
        match entry.days_until_expiry() {
            None => expiry.untracked += 1,
            Some(d) if d < 0 => expiry.expired += 1,
            Some(d) if d <= 7 => expiry.expiring_soon += 1,
            Some(_) => expiry.healthy += 1,
        }
    }

    let score = compute_score(&dist, &reused_groups, &expiry, dist.total);
    let recommendations = build_recommendations(&dist, &reused_groups, &expiry, dist.total);

    SecurityReport {
        tier,
        total_entries: total,
        strength_dist: dist,
        reused_groups,
        weak_entry_ids,
        expiry,
        score,
        recommendations,
    }
}

fn compute_score(
    dist: &StrengthDistribution,
    reused: &[ReusedGroup],
    expiry: &ExpirySummary,
    total: usize,
) -> u8 {
    if total == 0 {
        return 100; // empty tier, nothing to fault
    }

    let mut score: f64 = 100.0;

    // Strength penalty: weighted by how weak
    let weak_ratio = (dist.very_weak as f64 * 2.0 + dist.weak as f64) / total as f64;
    score -= weak_ratio * 35.0;

    // Reuse penalty: each reused entry beyond the first in a group costs points
    let reused_count: usize = reused.iter().map(|g| g.entry_ids.len() - 1).sum();
    let reuse_ratio = reused_count as f64 / total as f64;
    score -= reuse_ratio * 25.0;

    // Expiry penalty
    let expired_ratio = expiry.expired as f64 / total as f64;
    score -= expired_ratio * 15.0;

    score.clamp(0.0, 100.0).round() as u8
}

fn build_recommendations(
    dist: &StrengthDistribution,
    reused: &[ReusedGroup],
    expiry: &ExpirySummary,
    total: usize,
) -> Vec<String> {
    let mut recs = Vec::new();

    if total == 0 {
        recs.push("No password-bearing entries in this tier yet, nothing to report.".to_string());
        return recs;
    }

    if dist.very_weak + dist.weak > 0 {
        recs.push(format!(
            "{} password(s) are weak, consider regenerating with the 24+ character generator.",
            dist.very_weak + dist.weak
        ));
    }
    if !reused.is_empty() {
        let total_reused: usize = reused.iter().map(|g| g.entry_ids.len()).sum();
        recs.push(format!(
            "{} entries share passwords across {} group(s), each should have a unique password.",
            total_reused,
            reused.len()
        ));
    }
    if expiry.expired > 0 {
        recs.push(format!(
            "{} password(s) are past their expiry date.",
            expiry.expired
        ));
    }
    if expiry.expiring_soon > 0 {
        recs.push(format!(
            "{} password(s) expire within 7 days.",
            expiry.expiring_soon
        ));
    }

    if recs.is_empty() {
        recs.push("This tier looks healthy. Keep it up.".to_string());
    }

    recs
}

/// Convenience: generate a replacement password matching the security
/// requirements VaultKeeper users expect (24 chars, full charset).
pub fn suggest_replacement() -> String {
    let mut gen = PasswordGenerator::new();
    gen.generate(&crate::password::gen::PasswordOptions::default())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_entropy_classification() {
        assert_eq!(classify_strength(estimate_entropy_bits("abc")), "very_weak");
        // NOT "fair" -- this assertion was wrong before this fix. 25
        // lowercase-only characters, single word (no space/hyphen/
        // underscore separator, so the diceware branch never triggers):
        // log2(26) * 25 ≈ 117.5 bits, which is "strong" (60-127) per
        // classify_strength's own boundaries directly above, not "fair"
        // (36-59). Found while cross-verifying a Flutter port of this
        // exact function against this test, the port matched the
        // REAL behavior of estimate_entropy_bits, which is what exposed
        // that this literal didn't. Never caught before because this
        // module's #[cfg(test)] block is part of the full Tauri crate,
        // and `cargo test` on that full crate has never actually
        // succeeded in this project's sandbox (see the standing rustc-
        // version limitation noted throughout TODO.md) -- only isolated
        // scratch crates could be compiled and run for real here, so
        // this specific assertion was never actually exercised.
        assert_eq!(
            classify_strength(estimate_entropy_bits("correcthorsebatterystaple")),
            "strong"
        );
        assert_eq!(
            classify_strength(estimate_entropy_bits("xK9$mP2#vL8&qR5!wZ3@aB7^cD")),
            "excellent"
        );
    }

    #[test]
    fn test_diceware_entropy_bonus() {
        let bits = estimate_entropy_bits("correct horse battery staple");
        // 4 words * 12.9 = 51.6
        assert!(bits > 50.0 && bits < 53.0);
    }

    #[test]
    fn test_empty_tier_score_100() {
        let dist = StrengthDistribution {
            very_weak: 0,
            weak: 0,
            fair: 0,
            strong: 0,
            excellent: 0,
            total: 0,
        };
        let expiry = ExpirySummary {
            expired: 0,
            expiring_soon: 0,
            healthy: 0,
            untracked: 0,
        };
        assert_eq!(compute_score(&dist, &[], &expiry, 0), 100);
    }
}
