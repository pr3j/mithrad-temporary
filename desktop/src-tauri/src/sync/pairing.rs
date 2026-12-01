// src-tauri/src/sync/pairing.rs
//
// What the admin device encodes into the QR code. Scanning this, an
// action the person deliberately performs, pointing one device's camera
// at another they physically have in hand, IS the trust anchor for the
// whole pairing: it's how the joining device learns the admin's real
// public key without trusting the network at all. Mirrors
// lib/sync/pairing.dart exactly, including its wire field names
// (admin_pk, token, expires; device_id, device_pk, name), this needs
// to interoperate with a Flutter device on the other end of a real
// pairing, so the JSON shape isn't just "similar," it's identical.

use crate::crypto::aes::{EncryptedBlob, VaultCrypto};
use crate::sync::dart_time::{from_dart_iso8601, to_dart_iso8601};
use anyhow::Result;
use chrono::{DateTime, Duration, Utc};
use rand::RngCore;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use zeroize::Zeroizing;

pub struct PairingOffer {
    pub admin_public_key_bytes: [u8; 32],
    pub pairing_token_bytes: [u8; 32],
    pub expires_at: DateTime<Utc>,
}

impl PairingOffer {
    /// Admin side: generates a new offer, valid for `valid_for`.
    pub fn create(admin_public_key_bytes: [u8; 32], valid_for: Duration) -> Self {
        let mut token = [0u8; 32];
        rand::thread_rng().fill_bytes(&mut token);
        Self {
            admin_public_key_bytes,
            pairing_token_bytes: token,
            expires_at: Utc::now() + valid_for,
        }
    }

    pub fn to_qr_payload(&self) -> String {
        let json = serde_json::json!({
        "v": 1,
        "admin_pk": hex::encode(self.admin_public_key_bytes),
        "token": hex::encode(self.pairing_token_bytes),
        "expires": to_dart_iso8601(self.expires_at),
        });
        json.to_string()
    }

    /// Rejects malformed payloads and expired offers silently, never
    /// tells a scanning device WHY, same as the Dart version.
    pub fn from_qr_payload(payload: &str) -> Option<Self> {
        let json: serde_json::Value = serde_json::from_str(payload).ok()?;
        if json.get("v")?.as_i64()? != 1 {
            return None;
        }
        let admin_pk_bytes = hex::decode(json.get("admin_pk")?.as_str()?).ok()?;
        let admin_public_key_bytes: [u8; 32] = admin_pk_bytes.try_into().ok()?;
        let token_bytes = hex::decode(json.get("token")?.as_str()?).ok()?;
        let pairing_token_bytes: [u8; 32] = token_bytes.try_into().ok()?;
        let expires_at = from_dart_iso8601(json.get("expires")?.as_str()?)?;

        if Utc::now() > expires_at {
            return None;
        }
        Some(Self {
            admin_public_key_bytes,
            pairing_token_bytes,
            expires_at,
        })
    }

    /// Key used to encrypt the handshake messages that follow the QR
    /// scan, derived from the token, which only the two devices in
    /// physical proximity of each other ever see. SHA-256 is fine here
    /// (not Argon2): this is a 256-bit random token, not a
    /// human-guessable password, so there's no offline-guessing risk to
    /// slow down. Matches Dart's deriveHandshakeKey() exactly.
    pub fn derive_handshake_key(&self) -> Zeroizing<[u8; 32]> {
        let digest = Sha256::digest(self.pairing_token_bytes);
        Zeroizing::new(digest.into())
    }
}

/// Sent by the joining device to the admin device once it's scanned the
/// QR code, encrypted under the token-derived key.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PairingResponse {
    pub device_id: String,
    pub device_pk: String,
    pub name: String,
}

impl PairingResponse {
    pub fn from_this_device(device_id: &str, display_name: &str) -> Self {
        Self {
            device_id: device_id.to_string(),
            device_pk: device_id.to_string(), // device_id IS the pubkey hex, see device_identity.rs
            name: display_name.to_string(),
        }
    }

    /// Encrypts this response under the pairing offer's handshake key,
    /// what actually goes out over the LAN connection (base64-encoded
    /// into the outer wire envelope by service.rs, matching
    /// sync_service.dart's split between crypto here and transport
    /// there).
    pub fn encrypt_for(&self, offer: &PairingOffer) -> Result<EncryptedBlob> {
        let key = offer.derive_handshake_key();
        let crypto = VaultCrypto::from_zeroizing(key);
        let plaintext = serde_json::to_vec(self)?;
        crypto.encrypt(&plaintext)
    }

    /// Returns None on a wrong/expired token or tampered bytes, reject
    /// silently, don't leak which, matching Dart's contract exactly.
    pub fn decrypt_from(offer: &PairingOffer, blob: &EncryptedBlob) -> Option<Self> {
        let key = offer.derive_handshake_key();
        let crypto = VaultCrypto::from_zeroizing(key);
        let plaintext = crypto.decrypt(blob).ok()?;
        serde_json::from_slice(&plaintext).ok()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn qr_payload_roundtrips() {
        let offer = PairingOffer::create([7u8; 32], Duration::minutes(5));
        let payload = offer.to_qr_payload();
        let parsed = PairingOffer::from_qr_payload(&payload).expect("should parse");
        assert_eq!(parsed.admin_public_key_bytes, offer.admin_public_key_bytes);
        assert_eq!(parsed.pairing_token_bytes, offer.pairing_token_bytes);
    }

    #[test]
    fn expired_offer_is_rejected() {
        let offer = PairingOffer::create([1u8; 32], Duration::seconds(-1)); // already expired
        let payload = offer.to_qr_payload();
        assert!(PairingOffer::from_qr_payload(&payload).is_none());
    }

    #[test]
    fn malformed_payload_rejected_not_panicking() {
        assert!(PairingOffer::from_qr_payload("not json").is_none());
        assert!(PairingOffer::from_qr_payload("{}").is_none());
        assert!(PairingOffer::from_qr_payload(
            r#"{"v":2,"admin_pk":"aa","token":"bb","expires":"2099-01-01T00:00:00.000Z"}"#
        )
        .is_none());
    }

    #[test]
    fn full_handshake_roundtrip() {
        let offer = PairingOffer::create([9u8; 32], Duration::minutes(5));
        let response = PairingResponse::from_this_device("aabbcc", "Kid's Phone");
        let blob = response.encrypt_for(&offer).unwrap();

        let decrypted = PairingResponse::decrypt_from(&offer, &blob).expect("should decrypt");
        assert_eq!(decrypted.device_id, "aabbcc");
        assert_eq!(decrypted.name, "Kid's Phone");
    }

    #[test]
    fn wrong_offer_token_fails_to_decrypt() {
        let offer_a = PairingOffer::create([1u8; 32], Duration::minutes(5));
        let offer_b = PairingOffer::create([1u8; 32], Duration::minutes(5)); // different random token
        let response = PairingResponse::from_this_device("x", "y");
        let blob = response.encrypt_for(&offer_a).unwrap();
        assert!(PairingResponse::decrypt_from(&offer_b, &blob).is_none());
    }
}
