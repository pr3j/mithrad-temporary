// src-tauri/src/auth_chain.rs
//
// Multi-step master entry: the user can define an ordered sequence of
// authentication steps that must ALL succeed before the vault opens.
//
// Step 0 is always a Password step, its response is used to derive the
// master key via Argon2id. Steps 1+ are additional sequential gates; each
// has its own Argon2id hash stored in the vault. A wrong answer at any
// step produces the same generic "auth failed" error, the caller learns
// nothing about *which* step failed.
//
// Supported step kinds:
// Password, any string (passphrase, long password, etc.)
// Pattern, dot-connect sequence "0147" from a 3×3 grid (indices 0-8)
// SecurityQuestion, freeform question + answer (answer normalised before hash)
//
// SECURITY NOTES:
// • All hashes use Argon2id (same params as master-key derivation) with a
// per-step random salt. This prevents rainbow-table attacks on the gate
// hashes if the vault file leaks.
// • Gate hashes for steps 1+ are stored inside the encrypted vault body,
// an attacker who can't decrypt the vault can't even see what steps exist.
// • The `answer` fields are *never* serialised, they exist only in memory
// during the unlock flow and are zeroized when verification is done.

use crate::crypto::aes::{random_salt, VaultCrypto};
use crate::crypto::argon2::KeyDerivation;
use crate::crypto::sharding::{EncodedShard, ShardManager};
use anyhow::{anyhow, Result};
use rand::RngCore;
use serde::{Deserialize, Serialize};
use zeroize::{Zeroize, Zeroizing};

// ── Step kinds ─────────────────────────────────────────────────────────────────

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum StepKind {
    Password,
    Pattern,
    SecurityQuestion,
    /// A step kind this build doesn't know about (e.g. `passkey` or
    /// `security_key` from an older Mithrad that has since removed those
    /// features). Serialized back out as-is so it round-trips; verification
    /// always fails for it, which is the correct behaviour for a step the
    /// user can no longer prove.
    Other(String),
}

impl Serialize for StepKind {
    /// Always serializes as its plain wire-format string (including unknown
    /// kinds, which round-trip unchanged through the encrypted vault body).
    fn serialize<S: serde::Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
        serializer.serialize_str(self.as_str())
    }
}

// Tolerant deserialization: an unknown `kind` string used to make the ENTIRE
// vault fail to parse (strict enum serde error inside the encrypted body),
// which surfaced to the user as "Wrong password, or vault file is corrupted"
// even with a perfectly correct password. Now any unknown kind is preserved
// as StepKind::Other, the vault still opens, the unknown step just becomes
// an unpassable gate the user can remove from Settings -> Security Chain.
impl<'de> Deserialize<'de> for StepKind {
    fn deserialize<D>(deserializer: D) -> Result<Self, D::Error>
    where
        D: serde::Deserializer<'de>,
    {
        let s = String::deserialize(deserializer)?;
        Ok(match s.as_str() {
            "password" => StepKind::Password,
            "pattern" => StepKind::Pattern,
            "security_question" => StepKind::SecurityQuestion,
            other => StepKind::Other(other.to_string()),
        })
    }
}

impl StepKind {
    /// The wire-format name (snake_case), used by step_info consumers.
    pub fn as_str(&self) -> &str {
        match self {
            StepKind::Password => "password",
            StepKind::Pattern => "pattern",
            StepKind::SecurityQuestion => "security_question",
            StepKind::Other(s) => s.as_str(),
        }
    }

    /// True for kinds this build can actually verify. An `Other` step is kept
    /// (never silently dropped, silently rewriting someone's auth chain is
    /// worse than making them remove it explicitly) but can never be proven,
    /// so unlock stops at it and Security Chain offers a Remove button.
    pub fn is_verifiable(&self) -> bool {
        !matches!(self, StepKind::Other(_))
    }
}

// ── Stored step (serialised into the vault body) ──────────────────────────────

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AuthStep {
    pub kind: StepKind,
    /// For SecurityQuestion: the question text shown to the user.
    /// Empty for Password and Pattern steps.
    pub question: String,
    /// Argon2id hash of the normalised answer (hex-encoded).
    /// Step 0 uses this field to store the master-password *verifier*
    /// (a separate Argon2id hash distinct from the key-derivation hash).
    pub hash: String,
    /// Per-step salt for the verification hash (hex-encoded).
    pub salt_hex: String,
}

impl AuthStep {
    // ── Constructors ────────────────────────────────────────────────────────────

    /// Create a new Password step and compute its verification hash.
    pub fn new_password(password: &str) -> Result<Self> {
        let salt = random_salt();
        let hash = hash_answer(password, &salt)?;
        Ok(Self {
            kind: StepKind::Password,
            question: String::new(),
            hash,
            salt_hex: hex::encode(salt),
        })
    }

    /// Create a Pattern step. The pattern is the sequence of dot indices
    /// (e.g. connecting top-left -> top-centre -> middle = "012") joined into
    /// a string. The UI normalises it before passing here.
    /// Requires at least 4 connected dots (matches the Android convention)
    /// and only digits 0-8 with no repeats.
    pub fn new_pattern(pattern: &str) -> Result<Self> {
        validate_pattern(pattern)?;
        let salt = random_salt();
        let hash = hash_answer(pattern, &salt)?;
        Ok(Self {
            kind: StepKind::Pattern,
            question: String::new(),
            hash,
            salt_hex: hex::encode(salt),
        })
    }

    /// Create a SecurityQuestion step.
    pub fn new_security_question(question: &str, answer: &str) -> Result<Self> {
        let normalised = normalise_answer(answer);
        let salt = random_salt();
        let hash = hash_answer(&normalised, &salt)?;
        Ok(Self {
            kind: StepKind::SecurityQuestion,
            question: question.to_string(),
            hash,
            salt_hex: hex::encode(salt),
        })
    }

    // ── Verification ────────────────────────────────────────────────────────────

    /// Verify a user-supplied answer against the stored hash.
    /// Returns Ok(()) if it matches, Err("Auth failed") if not.
    /// The error message is deliberately generic.
    pub fn verify(&self, raw_answer: &str) -> Result<()> {
        // A step kind this build doesn't understand can never be verified,
        // the unlock flow stops at it and the user removes it explicitly.
        if !self.kind.is_verifiable() {
            return Err(anyhow!("Auth failed"));
        }
        let answer = match self.kind {
            StepKind::Password => raw_answer.to_string(),
            StepKind::Pattern => raw_answer.to_string(), // already normalised by UI
            StepKind::SecurityQuestion => normalise_answer(raw_answer),
            // Unreachable in practice (the is_verifiable guard above), but
            // the match must stay exhaustive, treating an unknown kind's
            // answer as opaque is the safest fallback.
            StepKind::Other(_) => raw_answer.to_string(),
        };

        let salt = hex::decode(&self.salt_hex).map_err(|_| anyhow!("Auth failed"))?;
        let salt32: [u8; 32] = salt.try_into().map_err(|_| anyhow!("Auth failed"))?;

        let computed = hash_answer(&answer, &salt32)?;

        // Constant-time comparison to prevent timing attacks.
        if !constant_time_eq(computed.as_bytes(), self.hash.as_bytes()) {
            return Err(anyhow!("Auth failed"));
        }
        Ok(())
    }
}

// ── Auth chain ─────────────────────────────────────────────────────────────────

/// The full ordered sequence of auth steps for this vault.
/// Stored inside the encrypted vault body (never plaintext on disk).
#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct AuthChain {
    pub steps: Vec<AuthStep>,
}

impl AuthChain {
    /// A chain with just one password step (the default on vault creation).
    pub fn single_password(password: &str) -> Result<Self> {
        Ok(Self {
            steps: vec![AuthStep::new_password(password)?],
        })
    }

    /// Add a step to the end of the chain.
    pub fn push(&mut self, step: AuthStep) {
        self.steps.push(step);
    }

    /// Remove step at index (not allowed for step 0, use replace_step_0 to
    /// change the master password).
    pub fn remove(&mut self, index: usize) -> Result<()> {
        if index == 0 {
            return Err(anyhow!(
                "Cannot remove step 0, use change_master_password instead"
            ));
        }
        if index >= self.steps.len() {
            return Err(anyhow!("Step index out of range"));
        }
        self.steps.remove(index);
        Ok(())
    }

    /// Replace step 0 (master password), used by change_master_password.
    /// Returns the new verifier step (caller is responsible for re-deriving the key).
    pub fn replace_step_0(&mut self, new_password: &str) -> Result<()> {
        self.steps[0] = AuthStep::new_password(new_password)?;
        Ok(())
    }

    pub fn len(&self) -> usize {
        self.steps.len()
    }
    pub fn is_empty(&self) -> bool {
        self.steps.is_empty()
    }

    /// Safe metadata about each step for the frontend (no hashes, no salts).
    pub fn step_info(&self) -> Vec<StepInfo> {
        self.steps
            .iter()
            .enumerate()
            .map(|(i, s)| StepInfo {
                index: i,
                kind: s.kind.clone(),
                question: s.question.clone(),
            })
            .collect()
    }
}

/// What the frontend receives, enough to render the unlock prompt, nothing sensitive.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct StepInfo {
    pub index: usize,
    pub kind: StepKind,
    pub question: String, // only populated for SecurityQuestion
}

// ── Emergency recovery (Shamir) ────────────────────────────────────────────────

/// An encrypted copy of the master key, wrapped with a recovery key that is
/// split into Shamir shares. Stored inside the vault body.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct EmergencyBlob {
    /// AES-256-GCM encryption of the 32-byte master key with the recovery key.
    pub enc_master_key: crate::crypto::aes::EncryptedBlob,
    /// Argon2id verifier of the recovery key (so reconstruction can be verified
    /// before attempting vault decryption).
    pub recovery_key_hash: String,
    pub recovery_key_salt: String,
    pub threshold: u8,
    pub total: u8,
}

impl EmergencyBlob {
    /// Set up emergency recovery: generates a random recovery key, splits it
    /// into `total` Shamir shares (any `threshold` of which reconstruct it),
    /// and encrypts a copy of the current master key with the recovery key.
    ///
    /// Returns the blob (stored inside the vault file's plaintext-adjacent
    /// header, see vault_file.rs, so it's readable WITHOUT the master
    /// password) and the share strings (shown to the user exactly once;
    /// Mithrad never persists them anywhere).
    pub fn create(
        master_key: &[u8; 32],
        threshold: u8,
        total: u8,
    ) -> Result<(Self, Vec<EncodedShard>)> {
        let mut recovery_key = [0u8; 32];
        rand::thread_rng().fill_bytes(&mut recovery_key);

        let shard_mgr = ShardManager::new(threshold, total);
        let shares = shard_mgr.split(&recovery_key)?;

        let crypto = VaultCrypto::new(recovery_key);
        let enc_master_key = crypto.encrypt(master_key)?;

        let salt = random_salt();
        let recovery_key_hex = hex::encode(recovery_key);
        let hash = hash_answer(&recovery_key_hex, &salt)?;

        recovery_key.zeroize();

        Ok((
            Self {
                enc_master_key,
                recovery_key_hash: hash,
                recovery_key_salt: hex::encode(salt),
                threshold,
                total,
            },
            shares,
        ))
    }

    /// Attempt recovery: combine shares, verify the reconstructed recovery
    /// key against the stored hash, then decrypt and return the master key.
    /// Fails generically on any error (wrong/insufficient shares, tampering).
    pub fn verify_and_recover(&self, shares: &[EncodedShard]) -> Result<Zeroizing<[u8; 32]>> {
        let shard_mgr = ShardManager::new(self.threshold, self.total);
        let recovered = shard_mgr
            .combine(shares)
            .map_err(|_| anyhow!("Recovery failed"))?;

        if recovered.len() != 32 {
            return Err(anyhow!("Recovery failed"));
        }
        let recovery_key_hex = hex::encode(&*recovered);

        let salt_bytes =
            hex::decode(&self.recovery_key_salt).map_err(|_| anyhow!("Recovery failed"))?;
        let salt32: [u8; 32] = salt_bytes
            .try_into()
            .map_err(|_| anyhow!("Recovery failed"))?;
        let computed_hash = hash_answer(&recovery_key_hex, &salt32)?;

        if !constant_time_eq(computed_hash.as_bytes(), self.recovery_key_hash.as_bytes()) {
            return Err(anyhow!("Recovery failed"));
        }

        let mut recovery_key = [0u8; 32];
        recovery_key.copy_from_slice(&recovered);
        let crypto = VaultCrypto::new(recovery_key);
        let master_key_bytes = crypto
            .decrypt(&self.enc_master_key)
            .map_err(|_| anyhow!("Recovery failed"))?;
        recovery_key.zeroize();

        if master_key_bytes.len() != 32 {
            return Err(anyhow!("Recovery failed"));
        }
        let mut mk = Zeroizing::new([0u8; 32]);
        mk.copy_from_slice(&master_key_bytes);
        Ok(mk)
    }
}

/// Covert duress trigger, ported from the Flutter app's design (see that
/// app's vault_format.dart for the fuller reasoning). Lives in the vault
/// file's clear header (vault_file.rs), same as EmergencyBlob, for the
/// same underlying reason: it has to be checkable from whatever was
/// typed as a password, BEFORE that password is verified as correct or
/// incorrect, including when the real password wasn't typed at all.
///
/// What's exposed here is a salted hash of the suffix and its length,
/// never the suffix itself, an attacker with the file can learn "a
/// duress feature might be configured, N characters long," not recover
/// the suffix or the master password from it. Same tradeoff every scheme
/// like this makes: deniability holds against someone watching you type,
/// not against forensic analysis of the file format.
///
/// NOTE: as of this port, only the DETECTION mechanism lives here.
/// unlock_vault checks this before normal password verification, and on
/// a match, reuses global_panic_wipe's decoy-preserving logic (see
/// tiered.rs) rather than a full destructive wipe, the real vault file
/// gets deleted for good (believability depends on that), and whatever
/// entries were tagged is_decoy get promoted to become the vault going
/// forward, protected by the typed input with the suffix stripped off.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DuressConfig {
    pub suffix_len: u8,
    /// Argon2id verifier of the suffix (hash_answer, same parameters as
    /// master-key derivation and EmergencyBlob's recovery-key hash),
    /// deliberately NOT the faster path some other pieces of this app
    /// use, since a wrong guess here should be exactly as expensive to
    /// brute-force offline as guessing the master password itself.
    pub suffix_hash: String,
    pub suffix_salt: String,
}

impl DuressConfig {
    /// Configures duress detection for [word]. The stored field names still
    /// say "suffix" for on-disk format compatibility, but the semantics
    /// are a standalone WORD matched anywhere in the unlock input. Unlike
    /// EmergencyBlob, there's no key-wrapping here, the hash is purely a
    /// detector, checked with the same Argon2id cost as a real password
    /// attempt, not a key used to decrypt anything.
    pub fn create(word: &str) -> Result<Self> {
        if word.is_empty() || word.len() > 255 {
            return Err(anyhow!("Duress word must be 1-255 characters"));
        }
        // The word is matched against alphanumeric-run tokens (see
        // tokenize), a word containing separators could never match any
        // token, silently producing a trigger that can never fire.
        if word.chars().any(|c| !c.is_alphanumeric()) {
            return Err(anyhow!(
                "Duress word must be a single word (letters and digits only)"
            ));
        }
        let salt = random_salt();
        let hash = hash_answer(word, &salt)?;
        Ok(Self {
            suffix_len: word.len() as u8,
            suffix_hash: hash,
            suffix_salt: hex::encode(salt),
        })
    }

    /// Scans [typed] for the configured duress word appearing as a
    /// standalone word, an alphanumeric run delimited by the start/end of
    /// the input or by non-alphanumeric characters, ANYWHERE in the input,
    /// not anchored to either end. Returns the matched word so the caller
    /// can strip every occurrence of it from the input and use the
    /// remainder as the real-password candidate.
    ///
    /// Word-level matching (not raw substring scanning) is deliberate:
    /// every candidate costs one full Argon2id hash, so testing every byte
    /// substring of a long input would take minutes. Words keep the worst
    /// case at one hash per word typed. Each candidate is verified with the
    /// same Argon2id cost as a master-password attempt, offline guessing
    /// of the duress word is exactly as expensive as guessing the password.
    /// Case-sensitive and untrimmed, like every other duress check: a
    /// trigger must be exact, not fuzzy.
    pub fn match_word(&self, typed: &str) -> Option<String> {
        let salt_bytes = hex::decode(&self.suffix_salt).ok()?;
        let salt32: [u8; 32] = salt_bytes.try_into().ok()?;
        for token in tokenize(typed) {
            if let Ok(computed) = hash_answer(&token, &salt32) {
                if constant_time_eq(computed.as_bytes(), self.suffix_hash.as_bytes()) {
                    return Some(token);
                }
            }
        }
        None
    }

    /// [typed] with every standalone occurrence of [word] removed, one
    /// adjacent separator eaten per occurrence (the one BEFORE when there
    /// is one, otherwise the one AFTER), then edge-trimmed. Everything
    /// else, punctuation included, is preserved byte-for-byte, so typing
    /// the duress word space-delimited around the real password (before,
    /// after, or both) always reduces to exactly that password.
    pub fn remove_word(&self, typed: &str, word: &str) -> String {
        let word_chars: Vec<char> = word.chars().collect();
        let chars: Vec<char> = typed.chars().collect();
        let mut out: Vec<char> = Vec::with_capacity(chars.len());
        let mut i = 0;
        while i < chars.len() {
            if chars[i..].starts_with(&word_chars) {
                // Eat one separator BEFORE the word if the previous emitted
                // character was one; otherwise eat one AFTER it.
                let ate_before = out.last().map(|c| !c.is_alphanumeric()).unwrap_or(false);
                if ate_before {
                    out.pop();
                }
                i += word_chars.len();
                if !ate_before && i < chars.len() && !chars[i].is_alphanumeric() {
                    i += 1;
                }
            } else {
                out.push(chars[i]);
                i += 1;
            }
        }
        out.into_iter().collect::<String>().trim().to_string()
    }
}

/// Split input into alphanumeric-run "words", the units the duress word
/// is matched against (see DuressConfig::match_word). Splitting on every
/// non-alphanumeric character means a duress word typed with any separator
/// (space, comma, "!", ...) is detected; a word glued inside another word
/// ("mybananapass") is deliberately NOT detected, that's the false-
/// positive safety of word matching, and the price of staying computationally
/// feasible with Argon2id.
pub fn tokenize(input: &str) -> Vec<String> {
    input
        .split(|c: char| !c.is_alphanumeric())
        .filter(|s| !s.is_empty())
        .map(|s| s.to_string())
        .collect()
}

// ── Gesture reveal (hidden-vault mode) ────────────────────────────────────────

/// The secret gesture that un-hides a vault in hidden mode, see
/// trigger_wrong_password_hidden in main.rs for the full flow it drives.
/// Stored in the vault file's clear header (vault_file.rs) so it can be
/// checked, and the reveal performed, while the real vault is hidden,
/// i.e. with no master password verified at all.
///
/// The gesture is deliberately THE SAME INPUT TYPES as a normal unlock
/// (a typed string, or a pattern string) so the reveal motion looks
/// identical to an ordinary unlock attempt to anyone watching over the
/// user's shoulder.
///
/// Why the two wrapped blobs: a gesture-only reveal has to reconstruct the
/// 32-byte MASTER KEY without the master password ever being typed (the
/// whole point of hidden mode is that the real password wasn't entered).
/// So the header carries the master key AES-256-GCM-wrapped under a key
/// derived from the gesture itself (`wrapped_master_key`). A file thief's
/// position is unchanged: offline-guessing the gesture is exactly as
/// expensive as guessing the master password (same Argon2id parameters,
/// and the verifier hash sits right next to it), and without either secret
/// the blobs are opaque. `wrapped_wrap_key` exists purely for password
/// rotation: change_master_password can unwrap the gesture wrap key with
/// the OLD master key and re-wrap both blobs under the NEW one without the
/// gesture being re-entered.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct GestureConfig {
    pub kind: StepKind,
    /// Argon2id verifier of the gesture (hash_answer, same parameters as
    /// every other stored verifier in this file).
    pub hash: String,
    /// Salt for the verifier hash (hex).
    pub salt: String,
    /// Salt for the reveal wrap-key derivation (hex). Deliberately separate
    /// from `salt` so verifier and wrap key never share input material.
    pub wrap_salt: String,
    /// The 32-byte master key, encrypted under the gesture-derived key.
    pub wrapped_master_key: crate::crypto::aes::EncryptedBlob,
    /// The gesture-derived wrap key, encrypted under the CURRENT master key.
    /// Lets change_master_password rotate both blobs without the gesture.
    pub wrapped_wrap_key: crate::crypto::aes::EncryptedBlob,
}

impl GestureConfig {
    /// Create a gesture config from a raw gesture input (a typed string or
    /// a pattern dot-string) plus the master key to wrap for the reveal.
    /// Normalisation matches how the same input type would be verified as a
    /// regular auth step, so configuring with what the user draws/types and
    /// later verifying what they draw/types agree.
    pub fn create(kind: StepKind, raw_gesture: &str, master_key: &[u8; 32]) -> Result<Self> {
        let normalised = normalise_gesture(kind.clone(), raw_gesture)?;

        let salt = random_salt();
        let hash = hash_answer(&normalised, &salt)?;

        let wrap_salt = random_salt();
        let wrap_key = KeyDerivation::new().derive_key(&normalised, &wrap_salt)?;
        let wrapped_master_key =
            crate::crypto::aes::VaultCrypto::new(*wrap_key).encrypt(master_key)?;
        let wrapped_wrap_key =
            crate::crypto::aes::VaultCrypto::new(*master_key).encrypt(&*wrap_key)?;

        Ok(Self {
            kind,
            hash,
            salt: hex::encode(salt),
            wrap_salt: hex::encode(wrap_salt),
            wrapped_master_key,
            wrapped_wrap_key,
        })
    }

    /// Verify a raw gesture input against the stored verifier. Returns false
    /// (never errors, never panics) on malformed stored state, exactly like
    /// verify_secret, a corrupt config must not crash an unlock attempt.
    pub fn matches(&self, raw_gesture: &str) -> bool {
        let normalised = match self.kind {
            StepKind::SecurityQuestion => normalise_answer(raw_gesture),
            _ => raw_gesture.to_string(),
        };
        let salt_bytes = match hex::decode(&self.salt) {
            Ok(b) => b,
            Err(_) => return false,
        };
        let salt32: [u8; 32] = match salt_bytes.try_into() {
            Ok(s) => s,
            Err(_) => return false,
        };
        let computed = match hash_answer(&normalised, &salt32) {
            Ok(h) => h,
            Err(_) => return false,
        };
        constant_time_eq(computed.as_bytes(), self.hash.as_bytes())
    }

    /// The reveal: reconstruct the master key from the gesture alone. Only
    /// call this after matches() succeeded, the derivation is the expensive
    /// Argon2id and the unwrap fails generically on a wrong gesture.
    pub fn reveal_master_key(&self, raw_gesture: &str) -> Result<Zeroizing<[u8; 32]>> {
        let normalised = normalise_gesture(self.kind.clone(), raw_gesture)?;
        let wrap_salt_bytes = hex::decode(&self.wrap_salt).map_err(|_| anyhow!("Auth failed"))?;
        let wrap_salt32: [u8; 32] = wrap_salt_bytes
            .try_into()
            .map_err(|_| anyhow!("Auth failed"))?;
        let wrap_key = KeyDerivation::new().derive_key(&normalised, &wrap_salt32)?;

        let bytes = crate::crypto::aes::VaultCrypto::new(*wrap_key)
            .decrypt(&self.wrapped_master_key)
            .map_err(|_| anyhow!("Auth failed"))?;
        if bytes.len() != 32 {
            return Err(anyhow!("Auth failed"));
        }
        let mut key = Zeroizing::new([0u8; 32]);
        key.copy_from_slice(&bytes);
        Ok(key)
    }
}

/// Shared normalisation/validation for gesture inputs, so create/matches/
/// reveal can never disagree about what was actually configured.
fn normalise_gesture(kind: StepKind, raw_gesture: &str) -> Result<String> {
    if !kind.is_verifiable() {
        return Err(anyhow!("Unsupported gesture kind"));
    }
    let normalised = match kind {
        StepKind::SecurityQuestion => normalise_answer(raw_gesture),
        _ => raw_gesture.to_string(),
    };
    if normalised.is_empty() {
        return Err(anyhow!("Gesture cannot be empty"));
    }
    if kind == StepKind::Pattern {
        validate_pattern(&normalised)?;
    }
    Ok(normalised)
}

// ── Helpers ────────────────────────────────────────────────────────────────────

/// Validate a pattern string: only digits 0-8, no repeats, at least 4 dots.
fn validate_pattern(pattern: &str) -> Result<()> {
    if pattern.len() < 4 {
        return Err(anyhow!("Pattern must connect at least 4 dots"));
    }
    let mut seen = [false; 9];
    for c in pattern.chars() {
        let d = c
            .to_digit(10)
            .ok_or_else(|| anyhow!("Pattern must contain only digits 0-8"))?;
        if d > 8 {
            return Err(anyhow!("Pattern must contain only digits 0-8"));
        }
        if seen[d as usize] {
            return Err(anyhow!("Pattern cannot reuse a dot"));
        }
        seen[d as usize] = true;
    }
    Ok(())
}

/// General-purpose Argon2id hash of a short secret (PIN, etc.), generating a
/// fresh random salt. Returns (hash_hex, salt_hex). Used by access_policy.rs
/// for tier PIN gates, same hashing strength as auth-chain steps.
pub fn hash_secret(value: &str) -> Result<(String, String)> {
    let salt = random_salt();
    let hash = hash_answer(value, &salt)?;
    Ok((hash, hex::encode(salt)))
}

/// Verify a secret against a previously-stored (hash_hex, salt_hex) pair.
/// Constant-time comparison; returns false on any malformed input rather
/// than erroring, since callers treat "not verified" uniformly.
pub fn verify_secret(value: &str, hash_hex: &str, salt_hex: &str) -> bool {
    let salt_bytes = match hex::decode(salt_hex) {
        Ok(b) => b,
        Err(_) => return false,
    };
    let salt32: [u8; 32] = match salt_bytes.try_into() {
        Ok(s) => s,
        Err(_) => return false,
    };
    let computed = match hash_answer(value, &salt32) {
        Ok(h) => h,
        Err(_) => return false,
    };
    constant_time_eq(computed.as_bytes(), hash_hex.as_bytes())
}

/// Normalise a security-question answer for consistent hashing.
/// Trims whitespace and lowercases. Does NOT strip punctuation, "it's"
/// and "its" are different answers and we want that.
fn normalise_answer(s: &str) -> String {
    s.trim().to_lowercase()
}

/// Hash a value with Argon2id (same parameters as master-key derivation).
/// Returns the hash as a lowercase hex string.
fn hash_answer(value: &str, salt: &[u8; 32]) -> Result<String> {
    let key = KeyDerivation::new().derive_key(value, salt)?;
    Ok(hex::encode(*key))
}

/// Constant-time byte-slice comparison to prevent timing oracles.
fn constant_time_eq(a: &[u8], b: &[u8]) -> bool {
    if a.len() != b.len() {
        return false;
    }
    let mut diff = 0u8;
    for (x, y) in a.iter().zip(b.iter()) {
        diff |= x ^ y;
    }
    diff == 0
}

#[cfg(test)]
mod duress_word_tests {
    use super::*;

    fn config(word: &str) -> DuressConfig {
        DuressConfig::create(word).unwrap()
    }

    #[test]
    fn test_word_matches_anywhere_in_input() {
        let cfg = config("banana");
        // Start, middle, end, alone, with punctuation around it.
        assert!(cfg.match_word("banana hunter2").is_some());
        assert!(cfg.match_word("hunter2 banana").is_some());
        assert!(cfg.match_word("hunter2 banana x9").is_some());
        assert!(cfg.match_word("banana").is_some());
        assert!(cfg.match_word("hunter2, banana!").is_some());
    }

    #[test]
    fn test_word_not_detected_glued_into_other_word() {
        // Word-level matching is deliberate (Argon2id cost): a word glued
        // inside another word must NOT fire. This is also the false-
        // positive safety for normal passwords containing the word.
        let cfg = config("banana");
        assert!(cfg.match_word("mybananapass").is_none());
    }

    #[test]
    fn test_no_false_positive_on_words_sharing_substring() {
        let cfg = config("banana");
        assert!(cfg.match_word("bananas").is_none());
        assert!(cfg.match_word("bandana").is_none());
    }

    #[test]
    fn test_case_sensitive_and_exact() {
        let cfg = config("Banana");
        assert!(cfg.match_word("Banana hunter2").is_some());
        assert!(cfg.match_word("banana hunter2").is_none());
    }

    #[test]
    fn test_remove_word_strips_all_occurrences_and_separators() {
        let cfg = config("banana");
        assert_eq!(cfg.remove_word("banana hunter2", "banana"), "hunter2");
        assert_eq!(cfg.remove_word("hunter2 banana", "banana"), "hunter2");
        assert_eq!(cfg.remove_word("hunter2 banana x9", "banana"), "hunter2 x9");
        assert_eq!(cfg.remove_word("banana", "banana"), "");
        // Multiple occurrences all go.
        assert_eq!(
            cfg.remove_word("banana hunter2 banana", "banana"),
            "hunter2"
        );
    }

    #[test]
    fn test_remove_word_preserves_other_punctuation() {
        let cfg = config("banana");
        // Punctuated passwords survive exactly: the word is typed
        // space-delimited and the space is what gets eaten.
        assert_eq!(
            cfg.remove_word("banana hunter2!? x9", "banana"),
            "hunter2!? x9"
        );
        assert_eq!(
            cfg.remove_word("hunter2!? banana x9", "banana"),
            "hunter2!? x9"
        );
        assert_eq!(cfg.remove_word("hunter2!? banana", "banana"), "hunter2!?");
    }

    #[test]
    fn test_create_rejects_multiword_or_punctuated_trigger() {
        assert!(DuressConfig::create("two words").is_err());
        assert!(DuressConfig::create("han-ana").is_err());
        assert!(DuressConfig::create("").is_err());
        assert!(DuressConfig::create("okword123").is_ok());
    }
}
