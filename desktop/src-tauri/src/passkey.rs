// src-tauri/src/passkey.rs
//
// Passkey / biometric unlock, a SECOND WAY to obtain the same master key
// that Argon2id would derive from the password, gated behind either:
//
// 1. WebAuthn PRF (preferred), a platform authenticator (Touch ID,
// Windows Hello, a hardware security key) computes a deterministic
// 32-byte secret via the PRF extension. This secret is HARDWARE-BOUND:
// it can only be recomputed by touching the same authenticator again.
// We use it to AES-256-GCM wrap the master key.
//
// 2. OS Keyring fallback, on platforms/authenticators without PRF
// support, we generate a random 32-byte "keyring key", store it in the
// OS's secure credential store (macOS Keychain, Windows Credential
// Manager, libsecret on Linux), and use IT to wrap the master key.
// The OS itself gates access to its keychain behind the user's login
// session / biometric prompt, we don't reimplement that gate.
//
// In both cases, the actual master key is never persisted anywhere in
// plaintext. What's stored (inside PasskeyConfig, in the vault file's
// plaintext-adjacent header, see vault_file.rs) is only an AES-GCM-wrapped
// copy of the master key, plus enough WebAuthn credential metadata to ask
// the authenticator to recompute the same PRF output next time.
//
// SECURITY NOTE ON "OFFLINE": WebAuthn's browser API requires a "relying
// party ID" that matches the page origin. Tauri serves the app from
// http://localhost:5173 (dev) or a custom scheme (prod), for PRF/WebAuthn
// to work in the packaged app, rpId is set to "localhost", which browsers
// and platform authenticators accept for local-only origins. No network
// request is ever made; the authenticator ceremony is 100% local IPC
// between the OS and the browser engine embedded in the Tauri webview.

use crate::crypto::aes::{random_salt, EncryptedBlob, VaultCrypto};
use anyhow::{anyhow, Result};
use serde::{Deserialize, Serialize};
use zeroize::Zeroizing;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum PasskeyMethod {
    /// WebAuthn PRF extension, hardware-bound, no OS keyring involved.
    WebauthnPrf,
    /// OS credential store (Keychain / Credential Manager / libsecret).
    OsKeyring,
}

/// Stored inside the vault file header, NOT inside the master-key-encrypted
/// body, since the whole point is unlocking without the password. Contains
/// no secrets in the WebauthnPrf case (the wrapped key is useless without
/// touching the authenticator again); in the OsKeyring case, the actual
/// wrapping key lives in the OS keychain, not in this struct or the vault
/// file, only a lookup handle (the keyring "account" identifier) is stored.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PasskeyConfig {
    pub method: PasskeyMethod,

    // ── WebAuthn PRF fields ──────────────────────────────────────────────────
    /// Base64 credential ID, needed to re-request the same credential from
    /// the authenticator on next unlock (via `allowCredentials`).
    pub credential_id: Option<String>,
    /// Fixed salt fed into the PRF extension's `eval.first`, must be
    /// identical on every unlock so the authenticator returns the same
    /// deterministic 32-byte output. NOT secret; it's just a domain
    /// separator, stored alongside the config.
    pub prf_salt: Option<String>, // hex
    /// The master key, AES-256-GCM-wrapped with the PRF output.
    pub wrapped_master_key: Option<EncryptedBlob>,

    // ── OS Keyring fields ────────────────────────────────────────────────────
    /// Keyring "account" name under the "Mithrad" service, used to look up
    /// the wrapping key in the OS credential store. Random per-setup so
    /// multiple named vaults (Family Mode) don't collide in one keychain.
    pub keyring_account: Option<String>,

    /// User-facing label for the platform authenticator used, if known
    /// (e.g. "Touch ID", "Windows Hello"). Cosmetic only.
    pub label: Option<String>,
    pub created_at: i64,
}

const KEYRING_SERVICE: &str = "Mithrad";

impl PasskeyConfig {
    /// Set up WebAuthn PRF unlock. Called after the frontend has already
    /// run navigator.credentials.create() with the PRF extension and
    /// obtained the resulting 32-byte PRF secret via
    /// navigator.credentials.get() immediately after (a "confirm" round-trip
    /// to prove the authenticator reliably reproduces the same output).
    pub fn setup_webauthn_prf(
        master_key: &[u8; 32],
        credential_id: &str,
        prf_output: &[u8; 32],
        label: Option<String>,
    ) -> Result<Self> {
        let prf_salt = random_salt();
        let crypto = VaultCrypto::new(*prf_output);
        let wrapped = crypto.encrypt(master_key)?;

        Ok(Self {
            method: PasskeyMethod::WebauthnPrf,
            credential_id: Some(credential_id.to_string()),
            prf_salt: Some(hex::encode(prf_salt)),
            wrapped_master_key: Some(wrapped),
            keyring_account: None,
            label,
            created_at: chrono::Utc::now().timestamp(),
        })
    }

    /// Recover the master key from a freshly-obtained PRF output (the
    /// frontend re-ran navigator.credentials.get() with the same prf_salt
    /// stored in this config and got the same deterministic secret back).
    pub fn unlock_with_prf(&self, prf_output: &[u8; 32]) -> Result<Zeroizing<[u8; 32]>> {
        if self.method != PasskeyMethod::WebauthnPrf {
            return Err(anyhow!(
                "This vault is not configured for WebAuthn PRF unlock"
            ));
        }
        let wrapped = self
            .wrapped_master_key
            .as_ref()
            .ok_or_else(|| anyhow!("No wrapped key stored"))?;
        let crypto = VaultCrypto::new(*prf_output);
        let bytes = crypto
            .decrypt(wrapped)
            .map_err(|_| anyhow!("Passkey unlock failed"))?;
        if bytes.len() != 32 {
            return Err(anyhow!("Passkey unlock failed"));
        }
        let mut mk = Zeroizing::new([0u8; 32]);
        mk.copy_from_slice(&bytes);
        Ok(mk)
    }

    /// Set up OS-keyring-backed unlock: generate a random wrapping key,
    /// store it in the OS credential store under a fresh random account
    /// name, and wrap the master key with it.
    pub fn setup_os_keyring(master_key: &[u8; 32], label: Option<String>) -> Result<Self> {
        use rand::RngCore;
        let mut wrap_key = [0u8; 32];
        rand::thread_rng().fill_bytes(&mut wrap_key);

        let account = format!("mithrad-vault-{}", uuid::Uuid::new_v4());
        let entry = keyring::Entry::new(KEYRING_SERVICE, &account)
            .map_err(|e| anyhow!("Could not access OS credential store: {}", e))?;
        entry
            .set_password(&hex::encode(wrap_key))
            .map_err(|e| anyhow!("Could not save to OS credential store: {}", e))?;

        let crypto = VaultCrypto::new(wrap_key);
        let wrapped = crypto.encrypt(master_key)?;
        wrap_key.iter_mut().for_each(|b| *b = 0); // best-effort local zeroize

        Ok(Self {
            method: PasskeyMethod::OsKeyring,
            credential_id: None,
            prf_salt: None,
            wrapped_master_key: Some(wrapped),
            keyring_account: Some(account),
            label,
            created_at: chrono::Utc::now().timestamp(),
        })
    }

    /// Recover the master key via the OS keyring. This will trigger the
    /// platform's own authentication prompt (Touch ID / Windows Hello /
    /// keychain password) the first time in a session on most platforms,
    /// that gate is provided by the OS, not by Mithrad.
    pub fn unlock_with_os_keyring(&self) -> Result<Zeroizing<[u8; 32]>> {
        if self.method != PasskeyMethod::OsKeyring {
            return Err(anyhow!(
                "This vault is not configured for OS keyring unlock"
            ));
        }
        let account = self
            .keyring_account
            .as_deref()
            .ok_or_else(|| anyhow!("No keyring account stored"))?;
        let wrapped = self
            .wrapped_master_key
            .as_ref()
            .ok_or_else(|| anyhow!("No wrapped key stored"))?;

        let entry = keyring::Entry::new(KEYRING_SERVICE, account)
            .map_err(|e| anyhow!("Could not access OS credential store: {}", e))?;
        let hex_key = entry
            .get_password()
            .map_err(|_| anyhow!("Biometric/keychain unlock failed or was cancelled"))?;
        let wrap_key_bytes =
            hex::decode(&hex_key).map_err(|_| anyhow!("Corrupted keyring entry"))?;
        if wrap_key_bytes.len() != 32 {
            return Err(anyhow!("Corrupted keyring entry"));
        }
        let mut wrap_key = [0u8; 32];
        wrap_key.copy_from_slice(&wrap_key_bytes);

        let crypto = VaultCrypto::new(wrap_key);
        let bytes = crypto
            .decrypt(wrapped)
            .map_err(|_| anyhow!("Passkey unlock failed"))?;
        wrap_key.iter_mut().for_each(|b| *b = 0);

        if bytes.len() != 32 {
            return Err(anyhow!("Passkey unlock failed"));
        }
        let mut mk = Zeroizing::new([0u8; 32]);
        mk.copy_from_slice(&bytes);
        Ok(mk)
    }

    /// Remove the OS keyring entry (called when the user disables passkey
    /// unlock, or during rekey since the wrapped key becomes stale).
    pub fn cleanup_os_keyring(&self) {
        if let Some(account) = &self.keyring_account {
            if let Ok(entry) = keyring::Entry::new(KEYRING_SERVICE, account) {
                let _ = entry.delete_password();
            }
        }
    }
}

/// Safe metadata for the frontend/unlock screen, never includes the
/// wrapped key or keyring account.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PasskeyStatus {
    pub configured: bool,
    pub method: Option<PasskeyMethod>,
    pub label: Option<String>,
    /// Only present for WebauthnPrf, the frontend needs this to call
    /// navigator.credentials.get() with the right allowCredentials + salt.
    pub credential_id: Option<String>,
    pub prf_salt: Option<String>,
}

impl From<&PasskeyConfig> for PasskeyStatus {
    fn from(c: &PasskeyConfig) -> Self {
        Self {
            configured: true,
            method: Some(c.method.clone()),
            label: c.label.clone(),
            credential_id: c.credential_id.clone(),
            prf_salt: c.prf_salt.clone(),
        }
    }
}
