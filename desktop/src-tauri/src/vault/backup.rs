// src-tauri/src/vault/backup.rs
// Backup system, encrypted with a separate Seed B (independent of master password).
// After a chaos swap, restoring a backup gives the attacker stale/junk data.

use anyhow::{anyhow, Result};
use base64::{engine::general_purpose::STANDARD as B64, Engine};
use rand::RngCore;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use zeroize::Zeroizing;

use super::entry::Tier;
use crate::crypto::aes::{random_salt, EncryptedBlob, VaultCrypto};

/// The backup header written to disk (no plaintext tier label, no timestamps).
#[derive(Debug, Serialize, Deserialize)]
pub struct BackupFile {
    pub version: u8,
    pub garbage_len: u16, // Random garbage appended to hide true size
    pub blob: EncryptedBlob,
    pub tail: Vec<u8>, // Random garbage bytes
}

pub struct BackupSystem {
    seed_b: Zeroizing<[u8; 64]>, // 512-bit seed, independent of master key
}

impl BackupSystem {
    pub fn new(seed_b: [u8; 64]) -> Self {
        Self {
            seed_b: Zeroizing::new(seed_b),
        }
    }

    pub fn random_seed() -> [u8; 64] {
        let mut seed = [0u8; 64];
        rand::thread_rng().fill_bytes(&mut seed);
        seed
    }

    /// Derive a 32-byte backup key for a specific tier (tier index 0/1/2).
    fn derive_backup_key(&self, tier_slot: usize) -> Zeroizing<[u8; 32]> {
        let mut hasher = Sha256::new();
        hasher.update(&*self.seed_b);
        hasher.update(&[tier_slot as u8]);
        hasher.update(b"Mithrad-backup-v1");
        let result = hasher.finalize();
        let mut key = Zeroizing::new([0u8; 32]);
        key.copy_from_slice(&result);
        key
    }

    /// Encrypt tier data and return a BackupFile (ready to serialize to disk).
    pub fn create_backup(&self, tier_slot: usize, data: &[u8]) -> Result<BackupFile> {
        let key = self.derive_backup_key(tier_slot);
        let crypto = VaultCrypto::new(*key);
        let blob = crypto.encrypt(data)?;

        // Append random garbage to mask the true size
        let garbage_len = rand::random::<u16>();
        let mut tail = vec![0u8; garbage_len as usize];
        rand::thread_rng().fill_bytes(&mut tail);

        Ok(BackupFile {
            version: 1,
            garbage_len,
            blob,
            tail,
        })
    }

    /// Decrypt a BackupFile back to raw bytes.
    pub fn restore_backup(
        &self,
        tier_slot: usize,
        file: &BackupFile,
    ) -> Result<Zeroizing<Vec<u8>>> {
        let key = self.derive_backup_key(tier_slot);
        let crypto = VaultCrypto::new(*key);
        crypto.decrypt(&file.blob)
    }

    /// Derive a 32-byte key for whole-vault backups (independent of the
    /// per-tier keys above, which exist for potential future granular use).
    fn derive_whole_vault_key(&self) -> Zeroizing<[u8; 32]> {
        let mut hasher = Sha256::new();
        hasher.update(&*self.seed_b);
        hasher.update(b"Mithrad-backup-wholevault-v1");
        let result = hasher.finalize();
        let mut key = Zeroizing::new([0u8; 32]);
        key.copy_from_slice(&result);
        key
    }

    /// Wrap the raw vault FILE bytes (the v2 on-disk format: salt + emergency
    /// section + master-key-encrypted body) in a second encryption layer
    /// keyed by Seed B. This is the function actually used for backups,
    /// it never decrypts or re-serializes vault contents, so the master-key
    /// encryption layer underneath is fully preserved. Restoring with Seed B
    /// alone returns the file exactly as it was at backup time; the user
    /// still needs their master password from that point in time to unlock it.
    pub fn backup_whole_vault(&self, vault_file_bytes: &[u8]) -> Result<BackupFile> {
        let key = self.derive_whole_vault_key();
        let crypto = VaultCrypto::new(*key);
        let blob = crypto.encrypt(vault_file_bytes)?;

        let garbage_len = rand::random::<u16>();
        let mut tail = vec![0u8; garbage_len as usize];
        rand::thread_rng().fill_bytes(&mut tail);

        Ok(BackupFile {
            version: 2,
            garbage_len,
            blob,
            tail,
        })
    }

    /// Unwrap a whole-vault BackupFile back into raw vault file bytes.
    pub fn restore_whole_vault(&self, file: &BackupFile) -> Result<Zeroizing<Vec<u8>>> {
        let key = self.derive_whole_vault_key();
        let crypto = VaultCrypto::new(*key);
        crypto.decrypt(&file.blob)
    }

    /// Encode a BackupFile as a base64 string (for copy-paste / QR export).
    pub fn encode_backup(file: &BackupFile) -> Result<String> {
        let bytes = serde_json::to_vec(file)?;
        Ok(B64.encode(&bytes))
    }

    /// Decode a base64 string back into a BackupFile.
    pub fn decode_backup(encoded: &str) -> Result<BackupFile> {
        let bytes = B64
            .decode(encoded)
            .map_err(|e| anyhow!("Base64 decode: {}", e))?;
        let file = serde_json::from_slice(&bytes)?;
        Ok(file)
    }

    /// Export Seed B as a mnemonic-style hex string (user stores offline).
    pub fn export_seed_b_hex(&self) -> Zeroizing<String> {
        let hex: String = self.seed_b.iter().map(|b| format!("{:02x}", b)).collect();
        Zeroizing::new(hex)
    }

    /// Import Seed B from a hex string.
    pub fn from_seed_b_hex(hex: &str) -> Result<Self> {
        let bytes = hex::decode(hex).map_err(|e| anyhow!("Hex decode: {}", e))?;
        if bytes.len() != 64 {
            return Err(anyhow!("Seed B must be 64 bytes (128 hex chars)"));
        }
        let mut seed = [0u8; 64];
        seed.copy_from_slice(&bytes);
        Ok(Self::new(seed))
    }
}
