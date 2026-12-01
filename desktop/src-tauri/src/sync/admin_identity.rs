// src-tauri/src/sync/admin_identity.rs
//
// The admin signing keypair, deliberately separate from both the vault
// master key and the per-device identity key, and protected by its own
// passphrase. Only the device(s) designated as admin ever hold this;
// every other paired device only ever sees the admin's PUBLIC key,
// learned once at pairing time, and uses it to verify, never to sign.
// Mirrors lib/sync/admin_identity.dart exactly, built on the SAME
// VaultCrypto/KeyDerivation this codebase already relies on everywhere
// else for password-based encryption, rather than a second hand-rolled
// implementation of that.

use crate::crypto::aes::VaultCrypto;
use crate::crypto::argon2::KeyDerivation;
use crate::sync::ed25519_signer::Ed25519KeyPair;
use anyhow::Result;
use std::fs;
use std::path::Path;

pub struct AdminIdentity;

impl AdminIdentity {
    fn file(data_dir: &Path) -> std::path::PathBuf {
        data_dir.join("sync").join("admin_identity.enc")
    }

    pub fn exists_on_this_device(data_dir: &Path) -> bool {
        Self::file(data_dir).exists()
    }

    /// Generates a new admin keypair, encrypts its seed under
    /// `passphrase`, and persists it. The passphrase itself is never
    /// stored, same discipline as the vault master password.
    pub fn generate_and_save(data_dir: &Path, passphrase: &str) -> Result<Ed25519KeyPair> {
        let kp = Ed25519KeyPair::generate();
        let seed = kp.extract_seed();

        let salt = crate::crypto::aes::random_salt();
        let key = KeyDerivation::new().derive_key(passphrase, &salt)?;
        let crypto = VaultCrypto::from_zeroizing(key);
        let blob = crypto.encrypt(&seed)?;

        let sync_dir = data_dir.join("sync");
        fs::create_dir_all(&sync_dir)?;
        let payload = serde_json::json!({
        "salt": hex::encode(salt),
        "nonce": hex::encode(blob.nonce),
        "ciphertext": hex::encode(&blob.ciphertext),
        });
        fs::write(Self::file(data_dir), serde_json::to_vec(&payload)?)?;

        Ok(kp)
    }

    /// Attempts to unlock the admin keypair with `passphrase`. Returns
    /// None on a wrong passphrase, missing file, or corrupt data, never
    /// panics, never partially succeeds.
    pub fn unlock(data_dir: &Path, passphrase: &str) -> Option<Ed25519KeyPair> {
        let path = Self::file(data_dir);
        let contents = fs::read(&path).ok()?;
        let payload: serde_json::Value = serde_json::from_slice(&contents).ok()?;

        let salt_bytes = hex::decode(payload.get("salt")?.as_str()?).ok()?;
        let salt: [u8; 32] = salt_bytes.try_into().ok()?;
        let nonce_bytes = hex::decode(payload.get("nonce")?.as_str()?).ok()?;
        let nonce: [u8; 12] = nonce_bytes.try_into().ok()?;
        let ciphertext = hex::decode(payload.get("ciphertext")?.as_str()?).ok()?;

        let key = KeyDerivation::new().derive_key(passphrase, &salt).ok()?;
        let crypto = VaultCrypto::from_zeroizing(key);
        let blob = crate::crypto::aes::EncryptedBlob { nonce, ciphertext };
        let seed_bytes = crypto.decrypt(&blob).ok()?;
        let seed: [u8; 32] = seed_bytes.as_slice().try_into().ok()?;

        Some(Ed25519KeyPair::from_seed(&seed))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn temp_dir() -> std::path::PathBuf {
        use std::time::{SystemTime, UNIX_EPOCH};
        let dir = std::env::temp_dir().join(format!(
            "mithrad_admin_id_test_{}",
            SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    #[test]
    fn generate_then_unlock_with_correct_passphrase_reproduces_same_key() {
        let dir = temp_dir();
        assert!(!AdminIdentity::exists_on_this_device(&dir));

        let original =
            AdminIdentity::generate_and_save(&dir, "correct horse battery staple").unwrap();
        assert!(AdminIdentity::exists_on_this_device(&dir));

        let unlocked = AdminIdentity::unlock(&dir, "correct horse battery staple").unwrap();
        assert_eq!(original.public_key_bytes, unlocked.public_key_bytes);

        // A signature made after unlocking from disk must still verify
        // against the public key recorded at generation time.
        let msg = b"admin approval payload";
        let sig = unlocked.sign(msg);
        assert!(crate::sync::ed25519_signer::ed25519_verify(
            msg,
            &sig,
            &original.public_key_bytes
        ));

        fs::remove_dir_all(&dir).ok();
    }

    #[test]
    fn unlock_with_wrong_passphrase_fails_cleanly() {
        let dir = temp_dir();
        AdminIdentity::generate_and_save(&dir, "the real passphrase").unwrap();
        assert!(AdminIdentity::unlock(&dir, "a wrong guess").is_none());
        fs::remove_dir_all(&dir).ok();
    }

    #[test]
    fn unlock_with_no_file_present_fails_cleanly() {
        let dir = temp_dir();
        assert!(AdminIdentity::unlock(&dir, "anything").is_none());
        fs::remove_dir_all(&dir).ok();
    }
}
