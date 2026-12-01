// src-tauri/src/sync/device_identity.rs
//
// This device's own identity keypair, used to authenticate which device
// sent a queue item, not to protect vault secrecy. Persisted as a
// 32-byte seed in the app's data directory. Mirrors
// lib/sync/device_identity.dart field-for-field, including its
// TODO(hardening) note: like the biometric-unlock gap, this would be
// stronger wrapped in an OS keychain (the `keyring` crate is already a
// dependency, used elsewhere in this codebase) instead of a plain file.
// Flagging rather than quietly shipping it as if it were already
// hardware-backed, same call made on the Flutter side, for parity.

use crate::sync::ed25519_signer::Ed25519KeyPair;
use anyhow::{anyhow, Result};
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use std::fs;
use std::path::Path;

pub struct DeviceIdentity {
    pub key_pair: Ed25519KeyPair,
    pub device_id: String, // hex of the public key, stable, collision-free
}

impl DeviceIdentity {
    fn identity_file(data_dir: &Path) -> std::path::PathBuf {
        data_dir.join("sync").join("device_identity.seed")
    }

    /// Loads this device's identity, generating and persisting a new one
    /// on first use. Not cached across calls the way the Dart version
    /// caches in a static, Rust call sites hold this behind the
    /// existing Mutex<AppState> pattern instead, so there's no separate
    /// cache to keep in sync with that.
    pub fn load(data_dir: &Path) -> Result<Self> {
        let sync_dir = data_dir.join("sync");
        fs::create_dir_all(&sync_dir)?;
        let path = Self::identity_file(data_dir);

        if path.exists() {
            let seed_hex = fs::read_to_string(&path)?;
            let seed_bytes = hex::decode(seed_hex.trim())
                .map_err(|e| anyhow!("corrupt device identity file: {}", e))?;
            let seed: [u8; 32] = seed_bytes
                .try_into()
                .map_err(|_| anyhow!("corrupt device identity file: wrong seed length"))?;
            let kp = Ed25519KeyPair::from_seed(&seed);
            let device_id = hex::encode(kp.public_key_bytes);
            return Ok(Self {
                key_pair: kp,
                device_id,
            });
        }

        let kp = Ed25519KeyPair::generate();
        let seed = kp.extract_seed();
        fs::write(&path, hex::encode(seed))?;
        let device_id = hex::encode(kp.public_key_bytes);
        Ok(Self {
            key_pair: kp,
            device_id,
        })
    }

    pub fn sign(&self, message: &[u8]) -> [u8; 64] {
        self.key_pair.sign(message)
    }
}

/// A peer device this device has paired with, as recorded locally after a
/// successful QR pairing handshake.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TrustedDevice {
    pub device_id: String,
    #[serde(with = "hex_bytes")]
    pub public_key_bytes: Vec<u8>,
    pub display_name: String,
    #[serde(with = "crate::sync::dart_time::serde_dart_time")]
    pub paired_at: DateTime<Utc>,
    pub is_admin: bool,
}

mod hex_bytes {
    use serde::{Deserialize, Deserializer, Serializer};

    pub fn serialize<S: Serializer>(bytes: &[u8], s: S) -> Result<S::Ok, S::Error> {
        s.serialize_str(&hex::encode(bytes))
    }

    pub fn deserialize<'de, D: Deserializer<'de>>(d: D) -> Result<Vec<u8>, D::Error> {
        let s = String::deserialize(d)?;
        hex::decode(&s).map_err(serde::de::Error::custom)
    }
}

/// Local store of every device this device has paired with, plus which
/// one(s) hold admin signing authority. Public keys aren't secret, so
/// this is plain JSON, its integrity matters, not its confidentiality.
pub struct TrustedDeviceStore;

impl TrustedDeviceStore {
    fn file(data_dir: &Path) -> std::path::PathBuf {
        data_dir.join("sync").join("trusted_devices.json")
    }

    pub fn load_all(data_dir: &Path) -> Vec<TrustedDevice> {
        let path = Self::file(data_dir);
        let Ok(contents) = fs::read_to_string(&path) else {
            return vec![];
        };
        serde_json::from_str(&contents).unwrap_or_default()
    }

    pub fn add_or_update(data_dir: &Path, device: TrustedDevice) -> Result<()> {
        let mut all = Self::load_all(data_dir);
        all.retain(|d| d.device_id != device.device_id);
        all.push(device);
        Self::save_all(data_dir, &all)
    }

    pub fn remove(data_dir: &Path, device_id: &str) -> Result<()> {
        let mut all = Self::load_all(data_dir);
        all.retain(|d| d.device_id != device_id);
        Self::save_all(data_dir, &all)
    }

    fn save_all(data_dir: &Path, devices: &[TrustedDevice]) -> Result<()> {
        let sync_dir = data_dir.join("sync");
        fs::create_dir_all(&sync_dir)?;
        let json = serde_json::to_string(devices)?;
        fs::write(Self::file(data_dir), json)?;
        Ok(())
    }

    pub fn current_admin(data_dir: &Path) -> Option<TrustedDevice> {
        Self::load_all(data_dir).into_iter().find(|d| d.is_admin)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn device_identity_persists_across_reload() {
        let dir = std::env::temp_dir().join(format!("mithrad_sync_test_{}", nonce_suffix()));
        fs::create_dir_all(&dir).unwrap();

        let first = DeviceIdentity::load(&dir).unwrap();
        let second = DeviceIdentity::load(&dir).unwrap();
        assert_eq!(first.device_id, second.device_id);
        assert_eq!(
            first.key_pair.public_key_bytes,
            second.key_pair.public_key_bytes
        );

        fs::remove_dir_all(&dir).ok();
    }

    #[test]
    fn trusted_device_store_roundtrips_and_finds_admin() {
        let dir = std::env::temp_dir().join(format!("mithrad_sync_test_{}", nonce_suffix()));
        fs::create_dir_all(&dir).unwrap();

        TrustedDeviceStore::add_or_update(
            &dir,
            TrustedDevice {
                device_id: "aa".into(),
                public_key_bytes: vec![1, 2, 3],
                display_name: "Admin device".into(),
                paired_at: Utc::now(),
                is_admin: true,
            },
        )
        .unwrap();
        TrustedDeviceStore::add_or_update(
            &dir,
            TrustedDevice {
                device_id: "bb".into(),
                public_key_bytes: vec![4, 5, 6],
                display_name: "Kid's phone".into(),
                paired_at: Utc::now(),
                is_admin: false,
            },
        )
        .unwrap();

        let all = TrustedDeviceStore::load_all(&dir);
        assert_eq!(all.len(), 2);
        let admin = TrustedDeviceStore::current_admin(&dir).unwrap();
        assert_eq!(admin.device_id, "aa");

        TrustedDeviceStore::remove(&dir, "bb").unwrap();
        assert_eq!(TrustedDeviceStore::load_all(&dir).len(), 1);

        fs::remove_dir_all(&dir).ok();
    }

    fn nonce_suffix() -> String {
        use std::time::{SystemTime, UNIX_EPOCH};
        format!(
            "{}",
            SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        )
    }
}
