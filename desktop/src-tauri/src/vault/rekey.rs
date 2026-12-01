// src-tauri/src/vault/rekey.rs
// Master password change: derive new master key, re-derive all tier keys,
// re-encrypt every entry's sensitive fields (password, totp_secret, hidden
// custom fields, attachments) with the new tier key, then swap salts.
//
// Slot map (chaos state) is preserved exactly, a password change must never
// reveal or reset which logical tier lives in which slot.

use anyhow::{anyhow, Result};
use zeroize::Zeroizing;

use super::entry::{CustomField, CustomFieldType, Tier};
use super::tiered::TieredVault;
use crate::crypto::{
    aes::{random_salt, VaultCrypto},
    argon2::KeyDerivation,
};

pub struct RekeyResult {
    pub new_master_salt: [u8; 32],
    pub new_master_key: Zeroizing<[u8; 32]>,
}

impl TieredVault {
    /// Change the master password. Caller must have already verified
    /// `old_password` against the current vault (e.g. by having unlocked it).
    ///
    /// Re-encrypts every slot's entries with freshly-derived tier keys based
    /// on the new master key + existing (or rotated) tier salts.
    pub fn rekey(
        &mut self,
        old_master_key: &[u8; 32],
        new_password: &str,
        rotate_tier_salts: bool,
    ) -> Result<RekeyResult> {
        // 1. Derive the new master key with a fresh master salt.
        let new_master_salt = random_salt();
        let new_master_key = KeyDerivation::new()
            .derive_key(new_password, &new_master_salt)
            .map_err(|e| anyhow!("key derivation failed: {}", e))?;

        // 2. For each slot, compute old tier key + new tier key, then
        // re-encrypt every entry's sensitive fields.
        for slot_idx in 0..3 {
            let old_tier_salt = self.tier_cfg[slot_idx].salt;

            let new_tier_salt = if rotate_tier_salts {
                random_salt()
            } else {
                old_tier_salt
            };

            let old_tier_key = TieredVault::derive_tier_key(old_master_key, &old_tier_salt);
            let new_tier_key = TieredVault::derive_tier_key(&new_master_key, &new_tier_salt);

            let old_crypto = VaultCrypto::new(*old_tier_key);
            let new_crypto = VaultCrypto::new(*new_tier_key);

            for entry in self.slots[slot_idx].iter_mut() {
                // Password (always present)
                let plaintext = old_crypto.decrypt(&entry.password).map_err(|e| {
                    anyhow!(
                        "rekey: failed to decrypt password for entry {}: {}",
                        entry.id,
                        e
                    )
                })?;
                entry.password = new_crypto.encrypt(&plaintext).map_err(|e| {
                    anyhow!(
                        "rekey: failed to re-encrypt password for entry {}: {}",
                        entry.id,
                        e
                    )
                })?;

                // TOTP secret (optional)
                if let Some(totp_blob) = &entry.totp_secret {
                    let pt = old_crypto.decrypt(totp_blob).map_err(|e| {
                        anyhow!(
                            "rekey: failed to decrypt totp for entry {}: {}",
                            entry.id,
                            e
                        )
                    })?;
                    entry.totp_secret = Some(new_crypto.encrypt(&pt).map_err(|e| {
                        anyhow!(
                            "rekey: failed to re-encrypt totp for entry {}: {}",
                            entry.id,
                            e
                        )
                    })?);
                }

                // Hidden custom fields
                for field in entry.custom_fields.iter_mut() {
                    if field.kind == CustomFieldType::Hidden {
                        rekey_custom_field(field, &old_crypto, &new_crypto)?;
                    }
                }

                // Attachments
                for att in entry.attachments.iter_mut() {
                    let pt = old_crypto.decrypt(&att.data).map_err(|e| {
                        anyhow!("rekey: failed to decrypt attachment {}: {}", att.id, e)
                    })?;
                    att.data = new_crypto.encrypt(&pt).map_err(|e| {
                        anyhow!("rekey: failed to re-encrypt attachment {}: {}", att.id, e)
                    })?;
                }
            }

            self.tier_cfg[slot_idx].salt = new_tier_salt;
        }

        // 3. Swap master salt last (slot_map / chaos sequence untouched).
        self.master_salt = new_master_salt;

        // 4. Replace the auth-chain's password-verifier step (step 0) so the
        // old master password no longer satisfies the gate. Steps 1+
        // (extra passwords, pattern, security questions) are untouched.
        self.auth_chain.replace_step_0(new_password)?;

        // 5. If an emergency-recovery blob exists, it encrypts the OLD master
        // key, it's now stale and would recover the wrong key. Invalidate
        // it; the user must re-run emergency setup after a password change.
        self.emergency_blob = None;

        // 6. Same reasoning for passkey/biometric unlock: the wrapped key
        // inside passkey_config is the OLD master key. Clean up any OS
        // keyring entry and drop the config, the user must re-register
        // a passkey after a password change.
        if let Some(cfg) = self.passkey_config.take() {
            cfg.cleanup_os_keyring();
        }

        // 7. Reveal gesture (hidden-vault mode): re-wrap BOTH blobs under the
        // new master key WITHOUT the gesture being re-entered, the
        // gesture-derived wrap key inside wrapped_wrap_key survives the
        // rotation unchanged, only its wrapping changes. Unlike
        // emergency_blob (which is deliberately invalidated because its
        // key material is unrecoverable without re-running Shamir setup),
        // the gesture stays live across a password change, silently
        // disabling hidden mode because the user rotated their password
        // would be a nasty surprise the next time they actually need it.
        // A malformed/stale config is dropped rather than failing the
        // whole rekey, a broken gesture must never brick a password
        // change.
        let mut drop_gesture = false;
        if let Some(g) = self.gesture_config.as_mut() {
            let wrap_key_bytes = VaultCrypto::new(*old_master_key)
                .decrypt(&g.wrapped_wrap_key)
                .ok()
                .filter(|b| b.len() == 32);
            if let Some(wk) = wrap_key_bytes {
                let mut wrap_key = Zeroizing::new([0u8; 32]);
                wrap_key.copy_from_slice(&wk);
                g.wrapped_master_key = VaultCrypto::new(*wrap_key)
                    .encrypt(&new_master_key[..])
                    .map_err(|e| anyhow!("rekey: failed to re-wrap gesture key: {}", e))?;
                g.wrapped_wrap_key = VaultCrypto::new(*new_master_key)
                    .encrypt(&*wrap_key)
                    .map_err(|e| anyhow!("rekey: failed to re-wrap gesture key: {}", e))?;
            } else {
                // Can't assign self.gesture_config while `g` still borrows it
                //, flag it and drop after the borrow ends.
                drop_gesture = true;
            }
        }
        if drop_gesture {
            self.gesture_config = None;
        }

        Ok(RekeyResult {
            new_master_salt,
            new_master_key,
        })
    }
}

fn rekey_custom_field(
    field: &mut CustomField,
    old_crypto: &VaultCrypto,
    new_crypto: &VaultCrypto,
) -> Result<()> {
    // field.value holds a serde_json-serialized EncryptedBlob for Hidden fields.
    let blob: crate::crypto::EncryptedBlob = serde_json::from_value(field.value.clone())
        .map_err(|e| anyhow!("rekey: bad hidden field blob {}: {}", field.id, e))?;

    let pt = old_crypto
        .decrypt(&blob)
        .map_err(|e| anyhow!("rekey: failed to decrypt hidden field {}: {}", field.id, e))?;

    let new_blob = new_crypto.encrypt(&pt).map_err(|e| {
        anyhow!(
            "rekey: failed to re-encrypt hidden field {}: {}",
            field.id,
            e
        )
    })?;

    field.value = serde_json::to_value(new_blob)
        .map_err(|e| anyhow!("rekey: serialize error for field {}: {}", field.id, e))?;

    Ok(())
}

/// Validates a new master password meets minimum requirements.
/// Returns Err with a human-readable reason if invalid.
pub fn validate_new_password(password: &str) -> Result<()> {
    if password.len() < 8 {
        return Err(anyhow!("Password must be at least 8 characters"));
    }
    if password.len() > 4096 {
        return Err(anyhow!("Password must be at most 4096 characters"));
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::crypto::aes::VaultCrypto as VC;
    use crate::vault::chaos::ChaosStep;
    use crate::vault::entry::Entry;

    #[test]
    fn test_rekey_preserves_decryptability() {
        let (mut vault, _) = TieredVault::new(
            "old-password-123",
            vec![
                ChaosStep::UnlockMid,
                ChaosStep::WipeLow,
                ChaosStep::UnlockHigh,
            ],
        )
        .unwrap();

        let old_master_key =
            TieredVault::derive_master_key("old-password-123", &vault.master_salt).unwrap();

        // Add an entry to Mid tier
        let tier_key =
            TieredVault::derive_tier_key(&old_master_key, &vault.tier_cfg[Tier::Mid.index()].salt);
        let crypto = VC::new(*tier_key);
        let enc_pw = crypto.encrypt_str("super-secret-pw").unwrap();
        let entry = Entry::new(Tier::Mid, "Test", "user", enc_pw, "https://example.com");
        let entry_id = entry.id.clone();
        vault.add_entry(entry);

        // Rekey
        let result = vault
            .rekey(&old_master_key, "new-password-456", true)
            .unwrap();

        // Decrypt with new key
        let new_tier_key = TieredVault::derive_tier_key(
            &result.new_master_key,
            &vault.tier_cfg[Tier::Mid.index()].salt,
        );
        let new_crypto = VC::new(*new_tier_key);
        let entry = vault.get_entry(&entry_id).unwrap();
        let decrypted = new_crypto.decrypt_str(&entry.password).unwrap();
        assert_eq!(decrypted.as_str(), "super-secret-pw");
    }

    #[test]
    fn test_validate_password() {
        assert!(validate_new_password("short").is_err());
        assert!(validate_new_password("a-good-password").is_ok());
        assert!(validate_new_password(&"a".repeat(4097)).is_err());
        assert!(validate_new_password(&"a".repeat(4096)).is_ok());
    }
}
