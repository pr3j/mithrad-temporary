// src-tauri/src/crypto/aes.rs
// AES-256-GCM authenticated encryption, hardware-accelerated on Intel/AMD (AES-NI)

use aes_gcm::{
    aead::{Aead, KeyInit},
    Aes256Gcm, Key, Nonce,
};
use anyhow::{anyhow, Result};
use rand::RngCore;
use serde::{Deserialize, Serialize};
use zeroize::{Zeroize, Zeroizing};

/// An encrypted blob: nonce + ciphertext packed together.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct EncryptedBlob {
    pub nonce: [u8; 12],     // 96-bit GCM nonce (random each encrypt)
    pub ciphertext: Vec<u8>, // AES-256-GCM ciphertext + 16-byte auth tag
}

pub struct VaultCrypto {
    key: Zeroizing<[u8; 32]>,
}

impl VaultCrypto {
    pub fn new(key: [u8; 32]) -> Self {
        Self {
            key: Zeroizing::new(key),
        }
    }

    pub fn from_zeroizing(key: Zeroizing<[u8; 32]>) -> Self {
        // Move the already-zeroizing key in without copying
        Self { key }
    }

    /// Encrypt plaintext bytes, returning nonce + ciphertext.
    pub fn encrypt(&self, plaintext: &[u8]) -> Result<EncryptedBlob> {
        let cipher = Aes256Gcm::new(Key::<Aes256Gcm>::from_slice(&*self.key));

        let mut nonce_bytes = [0u8; 12];
        rand::thread_rng().fill_bytes(&mut nonce_bytes);
        let nonce = Nonce::from_slice(&nonce_bytes);

        let ciphertext = cipher
            .encrypt(nonce, plaintext)
            .map_err(|e| anyhow!("Encrypt error: {}", e))?;

        Ok(EncryptedBlob {
            nonce: nonce_bytes,
            ciphertext,
        })
    }

    /// Decrypt an EncryptedBlob, returning plaintext wrapped in Zeroizing.
    pub fn decrypt(&self, blob: &EncryptedBlob) -> Result<Zeroizing<Vec<u8>>> {
        let cipher = Aes256Gcm::new(Key::<Aes256Gcm>::from_slice(&*self.key));
        let nonce = Nonce::from_slice(&blob.nonce);

        let plaintext = cipher
            .decrypt(nonce, blob.ciphertext.as_ref())
            .map_err(|_| anyhow!("Decryption failed, wrong key or tampered data"))?;

        Ok(Zeroizing::new(plaintext))
    }

    /// Convenience: encrypt a UTF-8 string.
    pub fn encrypt_str(&self, plaintext: &str) -> Result<EncryptedBlob> {
        self.encrypt(plaintext.as_bytes())
    }

    /// Convenience: decrypt to a UTF-8 string.
    pub fn decrypt_str(&self, blob: &EncryptedBlob) -> Result<Zeroizing<String>> {
        let bytes = self.decrypt(blob)?;
        let s = std::str::from_utf8(&bytes)
            .map_err(|e| anyhow!("UTF-8 decode error: {}", e))?
            .to_string();
        let mut z = Zeroizing::new(String::new());
        *z = s;
        Ok(z)
    }

    /// Convenience: encrypt arbitrary binary data.
    pub fn encrypt_bytes(&self, data: &[u8]) -> Result<EncryptedBlob> {
        self.encrypt(data)
    }

    /// Convenience: decrypt to raw bytes (for attachments).
    pub fn decrypt_bytes(&self, blob: &EncryptedBlob) -> Result<Vec<u8>> {
        let z = self.decrypt(blob)?;
        Ok(z.to_vec())
    }
}

impl Drop for VaultCrypto {
    fn drop(&mut self) {
        // key is Zeroizing<[u8;32]>, wiped automatically; nothing extra needed.
    }
}

/// Utility: fill a slice with cryptographically secure random bytes.
pub fn random_bytes(buf: &mut [u8]) {
    rand::thread_rng().fill_bytes(buf);
}

/// Utility: generate a random 32-byte salt.
pub fn random_salt() -> [u8; 32] {
    let mut salt = [0u8; 32];
    random_bytes(&mut salt);
    salt
}
