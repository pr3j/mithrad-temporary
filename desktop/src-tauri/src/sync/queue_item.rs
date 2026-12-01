// src-tauri/src/sync/queue_item.rs
//
// A pending change, encrypted under the vault master key (so it's
// opaque to the admin device until approved and actually applied, the
// admin is approving "device X wants to change entry Y," not reading
// the change itself), plus the admin's signed decision about it.
//
// IMPORTANT: signable_bytes() uses DIFFERENT field names ("origin",
// "op") than the wire JSON ("origin_device_id", "operation"), this
// matches lib/sync/queue_item.dart's own asymmetry exactly, not a typo.
// The admin's Ed25519 signature is computed over signable_bytes()'s
// exact byte sequence, so this has to stay byte-for-byte identical to
// what a Flutter device would compute for the same logical item, or
// cross-platform signature verification breaks silently. Verified in
// an isolated scratch crate against the equivalent Dart-shaped JSON
// construction before being written here.

use crate::crypto::aes::{EncryptedBlob, VaultCrypto};
use crate::sync::dart_time::to_dart_iso8601;
use crate::sync::ed25519_signer::{ed25519_verify, Ed25519KeyPair};
use crate::vault::entry::Tier;
use anyhow::Result;
use base64::{engine::general_purpose::STANDARD, Engine as _};
use chrono::{DateTime, Utc};
use serde::{Deserialize, Deserializer, Serialize, Serializer};
use sha2::{Digest, Sha256};

/// Dart's QueueItem/QueueApproval base64-encode every binary field as a
/// JSON string (base64Encode/base64Decode) rather than relying on
/// serde's default "array of numbers" representation for Vec<u8>/[u8;N]
/// -- these three modules match that wire format exactly. Missed this
/// on the first pass (the signing/verification tests all worked in
/// Rust-to-Rust roundtrips without ever touching the actual JSON shape)
/// and only caught it on a final read-through against the Dart source
/// directly, which is exactly why that final pass matters here.
mod serde_base64_opt_bytes {
    use super::*;

    pub fn serialize<S: Serializer>(v: &Option<Vec<u8>>, s: S) -> Result<S::Ok, S::Error> {
        match v {
            Some(bytes) => s.serialize_str(&STANDARD.encode(bytes)),
            None => s.serialize_none(),
        }
    }

    pub fn deserialize<'de, D: Deserializer<'de>>(d: D) -> Result<Option<Vec<u8>>, D::Error> {
        let opt: Option<String> = Option::deserialize(d)?;
        match opt {
            Some(s) => STANDARD
                .decode(&s)
                .map(Some)
                .map_err(serde::de::Error::custom),
            None => Ok(None),
        }
    }
}

mod serde_base64_opt_nonce {
    use super::*;

    pub fn serialize<S: Serializer>(v: &Option<[u8; 12]>, s: S) -> Result<S::Ok, S::Error> {
        match v {
            Some(bytes) => s.serialize_str(&STANDARD.encode(bytes)),
            None => s.serialize_none(),
        }
    }

    pub fn deserialize<'de, D: Deserializer<'de>>(d: D) -> Result<Option<[u8; 12]>, D::Error> {
        let opt: Option<String> = Option::deserialize(d)?;
        match opt {
            Some(s) => {
                let bytes = STANDARD.decode(&s).map_err(serde::de::Error::custom)?;
                let arr: [u8; 12] = bytes
                    .try_into()
                    .map_err(|_| serde::de::Error::custom("payload_nonce must be 12 bytes"))?;
                Ok(Some(arr))
            }
            None => Ok(None),
        }
    }
}

mod serde_base64_bytes {
    use super::*;

    pub fn serialize<S: Serializer>(v: &[u8], s: S) -> Result<S::Ok, S::Error> {
        s.serialize_str(&STANDARD.encode(v))
    }

    pub fn deserialize<'de, D: Deserializer<'de>>(d: D) -> Result<Vec<u8>, D::Error> {
        let s = String::deserialize(d)?;
        STANDARD.decode(&s).map_err(serde::de::Error::custom)
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum QueueOperation {
    Create,
    Update,
    Delete,
}

impl QueueOperation {
    fn as_str(&self) -> &'static str {
        match self {
            QueueOperation::Create => "create",
            QueueOperation::Update => "update",
            QueueOperation::Delete => "delete",
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct QueueItem {
    pub id: String,
    pub origin_device_id: String,
    #[serde(with = "crate::sync::dart_time::serde_dart_time")]
    pub created_at: DateTime<Utc>,
    pub operation: QueueOperation,
    pub entry_id: String,
    /// Which tier the entry belongs to -- needed by whichever device
    /// applies this item, to derive the correct tier key. Included in
    /// signable_bytes() like every other field: tampering with the
    /// target tier after signing (e.g. redirecting a Low-tier change to
    /// apply against High) must invalidate the approval.
    pub tier: Tier,
    #[serde(default, with = "serde_base64_opt_bytes")]
    pub encrypted_payload: Option<Vec<u8>>,
    #[serde(default, with = "serde_base64_opt_nonce")]
    pub payload_nonce: Option<[u8; 12]>,
}

impl QueueItem {
    pub fn new_create_or_update(
        origin_device_id: &str,
        operation: QueueOperation,
        tier: Tier,
        entry_id: &str,
        vault_master_crypto: &VaultCrypto,
        entry_plaintext_json: &[u8],
    ) -> Result<Self> {
        let blob = vault_master_crypto.encrypt(entry_plaintext_json)?;
        Ok(Self {
            id: uuid::Uuid::new_v4().to_string(),
            origin_device_id: origin_device_id.to_string(),
            created_at: Utc::now(),
            operation,
            entry_id: entry_id.to_string(),
            tier,
            encrypted_payload: Some(blob.ciphertext),
            payload_nonce: Some(blob.nonce),
        })
    }

    pub fn new_delete(origin_device_id: &str, tier: Tier, entry_id: &str) -> Self {
        Self {
            id: uuid::Uuid::new_v4().to_string(),
            origin_device_id: origin_device_id.to_string(),
            created_at: Utc::now(),
            operation: QueueOperation::Delete,
            entry_id: entry_id.to_string(),
            tier,
            encrypted_payload: None,
            payload_nonce: None,
        }
    }

    /// Decrypts the payload for an applied Create/Update item. Callers
    /// must have already verified a QueueApproval for this exact item
    /// before calling this, decrypting alone doesn't imply approval.
    pub fn decrypt_payload(&self, vault_master_crypto: &VaultCrypto) -> Result<Option<Vec<u8>>> {
        match (&self.encrypted_payload, &self.payload_nonce) {
            (Some(ciphertext), Some(nonce)) => {
                let blob = EncryptedBlob {
                    nonce: *nonce,
                    ciphertext: ciphertext.clone(),
                };
                let plaintext = vault_master_crypto.decrypt(&blob)?;
                Ok(Some(plaintext.to_vec()))
            }
            _ => Ok(None),
        }
    }

    /// The canonical bytes the admin actually signs. Deliberately
    /// includes only a HASH of the payload, not the payload itself
    /// (the admin never decrypts it), but every OTHER field is
    /// included directly, so altering any of them after signing
    /// invalidates the approval.
    pub fn signable_bytes(&self) -> Vec<u8> {
        let payload_hash: [u8; 32] = match &self.encrypted_payload {
            Some(p) => Sha256::digest(p).into(),
            None => [0u8; 32],
        };
        let canonical = serde_json::json!({
        "id": self.id,
        "origin": self.origin_device_id,
        "created_at": to_dart_iso8601(self.created_at),
        "op": self.operation.as_str(),
        "entry_id": self.entry_id,
        "tier": self.tier,
        "payload_hash": hex::encode(payload_hash),
        });
        serde_json::to_vec(&canonical).unwrap()
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct QueueApproval {
    pub queue_item_id: String,
    #[serde(with = "crate::sync::dart_time::serde_dart_time")]
    pub approved_at: DateTime<Utc>,
    #[serde(with = "serde_base64_bytes")]
    pub signature: Vec<u8>,
}

impl QueueApproval {
    /// Admin side: sign off on `item`.
    pub fn sign(item: &QueueItem, admin_kp: &Ed25519KeyPair) -> Self {
        Self {
            queue_item_id: item.id.clone(),
            approved_at: Utc::now(),
            signature: admin_kp.sign(&item.signable_bytes()).to_vec(),
        }
    }

    /// Any device: verify this approval actually covers `item` (not a
    /// different item with a swapped-in id) and was signed by the known
    /// admin public key.
    pub fn verify(&self, item: &QueueItem, admin_public_key_bytes: &[u8]) -> bool {
        if self.queue_item_id != item.id {
            return false;
        }
        ed25519_verify(
            &item.signable_bytes(),
            &self.signature,
            admin_public_key_bytes,
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::sync::dart_time::from_dart_iso8601;

    fn sample_item(id: &str, entry_id: &str, payload: Option<Vec<u8>>) -> QueueItem {
        QueueItem {
            id: id.into(),
            origin_device_id: "device-a".into(),
            created_at: from_dart_iso8601("2026-08-24T00:00:00.000Z").unwrap(),
            operation: QueueOperation::Update,
            entry_id: entry_id.into(),
            tier: Tier::Mid,
            encrypted_payload: payload,
            payload_nonce: None,
        }
    }

    #[test]
    fn admin_approval_verifies_against_admin_public_key() {
        let admin = Ed25519KeyPair::generate();
        let item = sample_item("item-1", "entry-1", Some(b"ciphertext bytes".to_vec()));
        let approval = QueueApproval::sign(&item, &admin);
        assert!(approval.verify(&item, &admin.public_key_bytes));
    }

    #[test]
    fn approval_does_not_verify_against_a_different_admin_key() {
        let real_admin = Ed25519KeyPair::generate();
        let impostor = Ed25519KeyPair::generate();
        let item = sample_item("item-1", "entry-1", None);
        let approval = QueueApproval::sign(&item, &real_admin);
        assert!(!approval.verify(&item, &impostor.public_key_bytes));
    }

    #[test]
    fn approval_does_not_transfer_to_a_different_item_id() {
        let admin = Ed25519KeyPair::generate();
        let item_a = sample_item("item-A", "entry-1", Some(b"payload".to_vec()));
        let item_b = sample_item("item-B", "entry-1", Some(b"payload".to_vec()));
        let approval = QueueApproval::sign(&item_a, &admin);
        assert!(!approval.verify(&item_b, &admin.public_key_bytes));
    }

    #[test]
    fn altering_entry_id_after_signing_invalidates_the_approval() {
        let admin = Ed25519KeyPair::generate();
        let item = sample_item("item-1", "entry-1", None);
        let approval = QueueApproval::sign(&item, &admin);
        let mut tampered = item.clone();
        tampered.entry_id = "entry-2".into();
        assert!(!approval.verify(&tampered, &admin.public_key_bytes));
    }

    #[test]
    fn altering_operation_after_signing_invalidates_the_approval() {
        let admin = Ed25519KeyPair::generate();
        let item = sample_item("item-1", "entry-1", None);
        let approval = QueueApproval::sign(&item, &admin);
        let mut tampered = item.clone();
        tampered.operation = QueueOperation::Delete;
        assert!(!approval.verify(&tampered, &admin.public_key_bytes));
    }

    #[test]
    fn altering_payload_after_signing_invalidates_the_approval() {
        let admin = Ed25519KeyPair::generate();
        let item = sample_item("item-1", "entry-1", Some(b"original".to_vec()));
        let approval = QueueApproval::sign(&item, &admin);
        let mut tampered = item.clone();
        tampered.encrypted_payload = Some(b"swapped!".to_vec());
        assert!(!approval.verify(&tampered, &admin.public_key_bytes));
    }

    #[test]
    fn encrypt_then_decrypt_payload_roundtrip() {
        use zeroize::Zeroizing;
        let key = Zeroizing::new([3u8; 32]);
        let crypto = VaultCrypto::from_zeroizing(key);
        let item = QueueItem::new_create_or_update(
            "device-a",
            QueueOperation::Create,
            Tier::Mid,
            "entry-1",
            &crypto,
            b"{\"title\":\"secret\"}",
        )
        .unwrap();

        let decrypted = item.decrypt_payload(&crypto).unwrap().unwrap();
        assert_eq!(decrypted, b"{\"title\":\"secret\"}");
    }

    #[test]
    fn wrong_key_fails_to_decrypt_payload() {
        use zeroize::Zeroizing;
        let key_a = Zeroizing::new([3u8; 32]);
        let key_b = Zeroizing::new([9u8; 32]);
        let crypto_a = VaultCrypto::from_zeroizing(key_a);
        let crypto_b = VaultCrypto::from_zeroizing(key_b);
        let item = QueueItem::new_create_or_update(
            "device-a",
            QueueOperation::Create,
            Tier::Mid,
            "entry-1",
            &crypto_a,
            b"secret",
        )
        .unwrap();
        assert!(item.decrypt_payload(&crypto_b).is_err());
    }

    #[test]
    fn delete_operation_has_no_payload_and_still_signs() {
        let admin = Ed25519KeyPair::generate();
        let item = QueueItem::new_delete("device-a", Tier::Mid, "entry-1");
        assert!(item.encrypted_payload.is_none());
        let approval = QueueApproval::sign(&item, &admin);
        assert!(approval.verify(&item, &admin.public_key_bytes));
    }

    #[test]
    fn wire_json_encodes_binary_fields_as_base64_strings_not_number_arrays() {
        // The actual bug caught on final review: Dart's toJson() uses
        // base64Encode for encrypted_payload/payload_nonce/signature --
        // serde's default Vec<u8>/[u8;N] behavior would instead produce
        // a JSON array of numbers, which a Flutter device's fromJson()
        // (expecting a base64 string) would fail to parse entirely.
        let item = QueueItem {
            id: "item-1".into(),
            origin_device_id: "device-a".into(),
            created_at: from_dart_iso8601("2026-08-24T00:00:00.000Z").unwrap(),
            operation: QueueOperation::Update,
            entry_id: "entry-1".into(),
            tier: Tier::Mid,
            encrypted_payload: Some(vec![1, 2, 3, 255]),
            payload_nonce: Some([9u8; 12]),
        };
        let wire = serde_json::to_value(&item).unwrap();
        assert!(
            wire.get("encrypted_payload").unwrap().is_string(),
            "encrypted_payload must serialize as a base64 STRING, not a number array"
        );
        assert!(
            wire.get("payload_nonce").unwrap().is_string(),
            "payload_nonce must serialize as a base64 STRING, not a number array"
        );

        // Round-trip through the wire format and confirm the bytes survive.
        let roundtripped: QueueItem = serde_json::from_value(wire).unwrap();
        assert_eq!(roundtripped.encrypted_payload, Some(vec![1, 2, 3, 255]));
        assert_eq!(roundtripped.payload_nonce, Some([9u8; 12]));
    }

    #[test]
    fn approval_signature_wire_format_is_base64_string() {
        let admin = Ed25519KeyPair::generate();
        let item = sample_item("item-1", "entry-1", None);
        let approval = QueueApproval::sign(&item, &admin);
        let wire = serde_json::to_value(&approval).unwrap();
        assert!(wire.get("signature").unwrap().is_string());

        let roundtripped: QueueApproval = serde_json::from_value(wire).unwrap();
        assert_eq!(roundtripped.signature, approval.signature);
        assert!(roundtripped.verify(&item, &admin.public_key_bytes));
    }

    #[test]
    fn altering_tier_after_signing_invalidates_the_approval() {
        // Redirecting an approved change to a different tier (e.g. Low
        // to High) must not silently verify -- tier is part of what the
        // admin actually approved, not incidental metadata.
        let admin = Ed25519KeyPair::generate();
        let item = sample_item("item-1", "entry-1", None);
        let approval = QueueApproval::sign(&item, &admin);
        let mut tampered = item.clone();
        tampered.tier = Tier::High;
        assert!(!approval.verify(&tampered, &admin.public_key_bytes));
    }

    #[test]
    fn wire_json_uses_operation_field_name_not_op() {
        // The wire/persisted format uses "operation"; only
        // signable_bytes() uses the shorter "op" -- confirm the two
        // don't get mixed up.
        let item = sample_item("item-1", "entry-1", None);
        let wire = serde_json::to_value(&item).unwrap();
        assert_eq!(wire.get("operation").unwrap().as_str().unwrap(), "update");
        assert!(wire.get("op").is_none());

        let signable = item.signable_bytes();
        let signable_json: serde_json::Value = serde_json::from_slice(&signable).unwrap();
        assert_eq!(signable_json.get("op").unwrap().as_str().unwrap(), "update");
        assert!(signable_json.get("operation").is_none());
    }
}
