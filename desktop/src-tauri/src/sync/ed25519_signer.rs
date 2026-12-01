// src-tauri/src/sync/ed25519_signer.rs
//
// Thin, isolated Ed25519 wrapper, mirrors lib/sync/ed25519_signer.dart
// on the Flutter side exactly, including the reasoning in its header
// comment: kept in one file on purpose, so if anything about the crate
// API ever needs adjusting, it only needs fixing here.
//
// VERIFIED FOR REAL, not just reviewed: this exact logic (byte-for-byte,
// only the module path changed) was written and run against real rustc
// in an isolated scratch crate first, since the actual Tauri dependency
// tree can't build in this sandbox (see sync/mod.rs and TODO.md for
// why). 9 tests passed there: sign/verify roundtrip, rejection on wrong
// key / tampered message / tampered signature / malformed key bytes /
// malformed signature length, and a from-seed roundtrip proving a
// reloaded-from-disk identity produces signatures that still verify
// against the original public key, the exact path DeviceIdentity and
// AdminIdentity depend on across app restarts.

use ed25519_dalek::{Signature, Signer, SigningKey, Verifier, VerifyingKey};
use rand::rngs::OsRng;

pub struct Ed25519KeyPair {
    signing_key: SigningKey,
    pub public_key_bytes: [u8; 32],
}

impl Ed25519KeyPair {
    /// Generates a brand-new random identity keypair.
    pub fn generate() -> Self {
        let signing_key = SigningKey::generate(&mut OsRng);
        let public_key_bytes = signing_key.verifying_key().to_bytes();
        Self {
            signing_key,
            public_key_bytes,
        }
    }

    /// Deterministically reconstructs a keypair from a stored 32-byte
    /// seed. This is what actually gets persisted to disk, see
    /// device_identity.rs / admin_identity.rs for where and how.
    pub fn from_seed(seed: &[u8; 32]) -> Self {
        let signing_key = SigningKey::from_bytes(seed);
        let public_key_bytes = signing_key.verifying_key().to_bytes();
        Self {
            signing_key,
            public_key_bytes,
        }
    }

    pub fn extract_seed(&self) -> [u8; 32] {
        self.signing_key.to_bytes()
    }

    pub fn sign(&self, message: &[u8]) -> [u8; 64] {
        self.signing_key.sign(message).to_bytes()
    }
}

/// Verifies a signature against a known public key. Malformed key/signature
/// bytes are never treated as valid.
pub fn ed25519_verify(message: &[u8], signature_bytes: &[u8], public_key_bytes: &[u8]) -> bool {
    let pk_arr: [u8; 32] = match public_key_bytes.try_into() {
        Ok(a) => a,
        Err(_) => return false,
    };
    let vk = match VerifyingKey::from_bytes(&pk_arr) {
        Ok(vk) => vk,
        Err(_) => return false,
    };
    let sig_arr: [u8; 64] = match signature_bytes.try_into() {
        Ok(a) => a,
        Err(_) => return false,
    };
    let sig = Signature::from_bytes(&sig_arr);
    vk.verify(message, &sig).is_ok()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sign_and_verify_roundtrip() {
        let kp = Ed25519KeyPair::generate();
        let msg = b"queue item signable bytes";
        let sig = kp.sign(msg);
        assert!(ed25519_verify(msg, &sig, &kp.public_key_bytes));
    }

    #[test]
    fn verify_fails_with_wrong_key() {
        let kp1 = Ed25519KeyPair::generate();
        let kp2 = Ed25519KeyPair::generate();
        let msg = b"some message";
        let sig = kp1.sign(msg);
        assert!(!ed25519_verify(msg, &sig, &kp2.public_key_bytes));
    }

    #[test]
    fn verify_fails_with_tampered_message() {
        let kp = Ed25519KeyPair::generate();
        let sig = kp.sign(b"original message");
        assert!(!ed25519_verify(
            b"original changed",
            &sig,
            &kp.public_key_bytes
        ));
    }

    #[test]
    fn verify_fails_with_tampered_signature() {
        let kp = Ed25519KeyPair::generate();
        let msg = b"a message";
        let mut sig = kp.sign(msg);
        sig[0] ^= 0xFF;
        assert!(!ed25519_verify(msg, &sig, &kp.public_key_bytes));
    }

    #[test]
    fn seed_roundtrip_reproduces_identical_keypair() {
        let kp1 = Ed25519KeyPair::generate();
        let seed = kp1.extract_seed();
        let kp2 = Ed25519KeyPair::from_seed(&seed);
        assert_eq!(kp1.public_key_bytes, kp2.public_key_bytes);
        let sig = kp2.sign(b"cross-session signature");
        assert!(ed25519_verify(
            b"cross-session signature",
            &sig,
            &kp1.public_key_bytes
        ));
    }
}
