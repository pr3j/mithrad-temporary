// src-tauri/src/fingerprint.rs
//
// Vault Fingerprint Phrase
//
// A deterministic, human-readable 5-word phrase derived from the vault's
// master key, used purely for VISUAL VERIFICATION, e.g. confirming that
// two devices, or a device and a Seed-B backup, represent the same vault
// without ever comparing raw key bytes or hex digests.
//
// This is the same idea as Bitwarden's "fingerprint phrase" or Signal's
// "safety numbers": it's derived one-way from secret material, but reveals
// nothing about the master key itself (SHA-256 is preimage-resistant, and
// 5 words from a 7776-word list is ~64.5 bits of output space, far smaller
// than the key, so it's intentionally a compressed, human-friendly
// fingerprint, not a usable proxy for the key).
//
// SECURITY NOTE: the phrase is derived from the MASTER KEY (post-Argon2id),
// not the password and not any auth-chain answers. It changes whenever the
// master password changes (rekey), so after a password change the user
// will see a different phrase, that's expected and intentional, since the
// underlying key really did change.

use sha2::{Digest, Sha256};

// Reuse the same bundled EFF large wordlist used by the diceware generator.
const WORDLIST: &str = include_str!("password/eff_wordlist.txt");

fn wordlist() -> Vec<&'static str> {
    WORDLIST
        .lines()
        .map(|l| l.trim())
        .filter(|l| !l.is_empty())
        .collect()
}

/// Derive a 5-word fingerprint phrase from the master key.
/// Deterministic: the same key always produces the same phrase.
pub fn fingerprint_phrase(master_key: &[u8; 32]) -> String {
    let words = wordlist();
    let word_count = words.len() as u64;

    // Domain-separate the hash so this never collides with any other use
    // of the master key (key derivation, encryption, etc.)
    let mut hasher = Sha256::new();
    hasher.update(master_key);
    hasher.update(b"Mithrad-fingerprint-phrase-v1");
    let digest = hasher.finalize();

    // Use 5 non-overlapping 4-byte chunks of the 32-byte digest to pick
    // 5 words via modulo. This is a fingerprint, not a key, modulo bias
    // is irrelevant here since we're not deriving secret material.
    let mut phrase_words = Vec::with_capacity(5);
    for i in 0..5 {
        let chunk = &digest[i * 4..i * 4 + 4];
        let n = u32::from_be_bytes(chunk.try_into().unwrap()) as u64;
        let idx = (n % word_count) as usize;
        phrase_words.push(words[idx]);
    }

    phrase_words.join("-")
}

/// Derive a short 4-character visual hash (hex) for compact display next to
/// the phrase, e.g. in a corner badge, useful when space is too tight for
/// the full phrase. Not used for any security decision, purely cosmetic.
pub fn fingerprint_short_hex(master_key: &[u8; 32]) -> String {
    let mut hasher = Sha256::new();
    hasher.update(master_key);
    hasher.update(b"Mithrad-fingerprint-short-v1");
    let digest = hasher.finalize();
    hex::encode(&digest[..2]).to_uppercase()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn deterministic_for_same_key() {
        let key = [7u8; 32];
        assert_eq!(fingerprint_phrase(&key), fingerprint_phrase(&key));
    }

    #[test]
    fn different_for_different_keys() {
        let key_a = [1u8; 32];
        let key_b = [2u8; 32];
        assert_ne!(fingerprint_phrase(&key_a), fingerprint_phrase(&key_b));
    }

    #[test]
    fn five_words_hyphenated() {
        let key = [42u8; 32];
        let phrase = fingerprint_phrase(&key);
        assert_eq!(phrase.split('-').count(), 5);
    }
}
