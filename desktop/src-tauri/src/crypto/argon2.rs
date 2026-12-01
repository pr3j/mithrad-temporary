// src-tauri/src/crypto/argon2.rs
// Argon2id key derivation, resists GPU and side-channel attacks

use anyhow::{anyhow, Result};
use argon2::{Algorithm, Argon2, Params, Version};
use zeroize::Zeroizing;

pub struct KeyDerivation {
    params: Params,
}

impl KeyDerivation {
    /// 256MB memory, 3 iterations, 4 threads -> ~0.5-1s on modern i5
    pub fn new() -> Self {
        let params = Params::new(
            262_144,  // 256 MB memory cost
            3,        // time cost (iterations)
            4,        // parallelism (4 threads)
            Some(32), // 256-bit output
        )
        .expect("valid argon2 params");

        Self { params }
    }

    /// Derive a 256-bit key from a password + salt.
    /// The returned array is wrapped in Zeroizing so it's wiped when dropped.
    pub fn derive_key(&self, password: &str, salt: &[u8; 32]) -> Result<Zeroizing<[u8; 32]>> {
        let mut output = Zeroizing::new([0u8; 32]);

        let argon2 = Argon2::new(Algorithm::Argon2id, Version::V0x13, self.params.clone());

        argon2
            .hash_password_into(password.as_bytes(), salt, output.as_mut())
            .map_err(|e| anyhow!("Argon2 error: {}", e))?;

        Ok(output)
    }

    /// Derive two independent keys (for master + tier separation) from the same password.
    pub fn derive_key_pair(
        &self,
        password: &str,
        salt_a: &[u8; 32],
        salt_b: &[u8; 32],
    ) -> Result<(Zeroizing<[u8; 32]>, Zeroizing<[u8; 32]>)> {
        let key_a = self.derive_key(password, salt_a)?;
        let key_b = self.derive_key(password, salt_b)?;
        Ok((key_a, key_b))
    }
}

impl Default for KeyDerivation {
    fn default() -> Self {
        Self::new()
    }
}
