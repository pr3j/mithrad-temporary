// src-tauri/src/decoy_sync.rs
//
// The decoy store, a separate file, readable via a key derived from the
// duress salt alone (never the real master password), so it can supply
// content the moment a duress-suffix match is detected, before any real
// password has been (or needs to be) verified. Direct Rust port of the
// Flutter app's decoy_vault_sync.dart, same design, same reasoning.
//
// Whenever the real vault saves (and duress is configured), the entries
// tagged is_decoy get re-encrypted under this separate key and written
// here. At duress-trigger time, unlock_vault reads straight from this
// file, it never needs to (and cannot) decrypt the real vault to get
// decoy content.

use anyhow::{anyhow, Result};
use sha2::{Digest, Sha256};
use std::path::Path;

use crate::auth_chain::DuressConfig;
use crate::crypto::aes::VaultCrypto;
use crate::vault::entry::Entry;

const MAGIC: &[u8; 4] = b"MDCY";

fn decoy_path(vault_path: &Path) -> std::path::PathBuf {
    let mut p = vault_path.to_path_buf();
    let stem = p
        .file_stem()
        .and_then(|s| s.to_str())
        .unwrap_or("vault")
        .to_string();
    p.set_file_name(format!("{stem}.decoy"));
    p
}

/// Same derivation used at write time and read time, domain-separated
/// from the suffix's own verification hash (DuressConfig::matches uses
/// Argon2id over the suffix itself; this is a fast SHA-256 over the
/// salt alone) so this key is never reused for anything else. Fast
/// hashing is appropriate here: the duress salt is 256 bits of random
/// data, not a human-guessable secret, so there's no offline-brute-force
/// risk to slow down.
fn derive_decoy_key(duress_salt_hex: &str) -> Result<[u8; 32]> {
    let salt_bytes = hex::decode(duress_salt_hex).map_err(|_| anyhow!("corrupt duress salt"))?;
    let mut hasher = Sha256::new();
    hasher.update(b"mithrad-decoy-key:");
    hasher.update(&salt_bytes);
    let digest = hasher.finalize();
    let mut key = [0u8; 32];
    key.copy_from_slice(&digest);
    Ok(key)
}

/// Call this whenever the real vault saves. Pulls every is_decoy entry
/// out of `slots`, re-encrypts just those under the duress-salt-derived
/// key, and writes them to the separate decoy file. No-op if duress isn't
/// configured, there's nothing to keep in sync with.
pub fn sync_from_real_vault(
    vault_path: &Path,
    slots: &[Vec<Entry>; 3],
    duress: &Option<DuressConfig>,
) -> Result<()> {
    let Some(duress) = duress else { return Ok(()) };

    let decoy_entries: Vec<&Entry> = slots.iter().flatten().filter(|e| e.is_decoy).collect();
    let json = serde_json::to_vec(&decoy_entries)?;

    let key = derive_decoy_key(&duress.suffix_salt)?;
    let crypto = VaultCrypto::new(key);
    let enc = crypto.encrypt(&json)?;
    let enc_json = serde_json::to_vec(&enc)?;

    let mut out = Vec::with_capacity(4 + 4 + enc_json.len());
    out.extend_from_slice(MAGIC);
    out.extend_from_slice(&(enc_json.len() as u32).to_be_bytes());
    out.extend_from_slice(&enc_json);

    std::fs::write(decoy_path(vault_path), out)?;
    Ok(())
}

/// Deletes the decoy store entirely. Used by the duress full wipe (see
/// trigger_duress_unlock in main.rs): a leftover shadow file would betray
/// that the vault it mirrored ever existed.
pub fn remove_decoy_store(vault_path: &Path) {
    let _ = std::fs::remove_file(decoy_path(vault_path));
}

/// Reads back whatever decoy entries were last synced, using a key
/// derived from the duress salt alone, this is what runs at
/// duress-trigger time, before any real password has been verified.
/// Returns an empty list rather than erroring if nothing was ever synced.
pub fn load_decoy_entries(vault_path: &Path, duress: &DuressConfig) -> Vec<Entry> {
    let path = decoy_path(vault_path);
    let Ok(bytes) = std::fs::read(&path) else {
        return Vec::new();
    };
    if bytes.len() < 8 || &bytes[0..4] != MAGIC {
        return Vec::new();
    }
    let len = u32::from_be_bytes(match bytes[4..8].try_into() {
        Ok(a) => a,
        Err(_) => return Vec::new(),
    }) as usize;
    if bytes.len() < 8 + len {
        return Vec::new();
    }

    let Ok(key) = derive_decoy_key(&duress.suffix_salt) else {
        return Vec::new();
    };
    let Ok(enc) = serde_json::from_slice::<crate::crypto::aes::EncryptedBlob>(&bytes[8..8 + len])
    else {
        return Vec::new();
    };
    let crypto = VaultCrypto::new(key);
    let Ok(plaintext) = crypto.decrypt_bytes(&enc) else {
        return Vec::new();
    };
    serde_json::from_slice::<Vec<Entry>>(&plaintext).unwrap_or_default()
}
