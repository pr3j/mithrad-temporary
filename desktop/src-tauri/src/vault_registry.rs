// src-tauri/src/vault_registry.rs
//
// Family Mode: lets the app manage multiple independent named vault files
// in the same data directory (e.g. "Dad.pvx", "Mom.pvx", "Kids Tablet.pvx").
//
// IMPORTANT SECURITY BOUNDARY: each named vault is a completely independent,
// separately-encrypted Mithrad vault with its own master password, its own
// auth chain, its own tiers, its own everything. This registry is purely an
// index, it stores ONLY display names, filenames, a UI colour, and a
// cosmetic "admin" flag for the picker screen. It contains zero secrets and
// grants zero technical access. Marking someone "admin" does NOT let them
// open another family member's vault, there is no backdoor here. It only
// means their entry shows a small crown badge in the picker. The actual
// security boundary between family members is the same Argon2id/AES-256-GCM
// protection every vault already has; family mode does not weaken it.
//
// The registry file (vaults.json) is plaintext JSON, intentionally readable
// before any vault is unlocked, the picker needs to show names before the
// user authenticates to anything.

use serde::{Deserialize, Serialize};
use std::fs;
use std::path::Path;

const REGISTRY_FILE: &str = "vaults.json";

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct VaultMeta {
    pub name: String,
    pub filename: String,
    pub color: String,
    pub created_at: i64,
    /// Cosmetic only, see module doc comment. Grants no cross-vault access.
    pub is_admin: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct VaultRegistry {
    pub vaults: Vec<VaultMeta>,
}

impl VaultRegistry {
    pub fn load(data_dir: &Path) -> Self {
        let path = data_dir.join(REGISTRY_FILE);
        fs::read_to_string(&path)
            .ok()
            .and_then(|s| serde_json::from_str(&s).ok())
            .unwrap_or_default()
    }

    pub fn save(&self, data_dir: &Path) -> std::io::Result<()> {
        let path = data_dir.join(REGISTRY_FILE);
        let json = serde_json::to_string_pretty(self).unwrap_or_else(|_| "{}".to_string());
        fs::write(path, json)
    }

    /// Turn a display name into a filesystem-safe, lowercase, hyphenated
    /// filename stem (e.g. "Dad's Tablet!" -> "dads-tablet").
    fn slugify(name: &str) -> String {
        let raw: String = name
            .chars()
            .map(|c| {
                if c.is_ascii_alphanumeric() {
                    c.to_ascii_lowercase()
                } else {
                    '-'
                }
            })
            .collect();
        let trimmed: String = raw
            .split('-')
            .filter(|s| !s.is_empty())
            .collect::<Vec<_>>()
            .join("-");
        if trimmed.is_empty() {
            "vault".to_string()
        } else {
            trimmed
        }
    }

    /// Register a new vault entry with a unique filename, WITHOUT creating
    /// the actual vault file (that happens separately via create_vault once
    /// the caller switches to this filename).
    pub fn add(&mut self, name: String, color: String, is_admin: bool) -> VaultMeta {
        let base = Self::slugify(&name);
        let mut slug = base.clone();
        let mut n = 1;
        while self
            .vaults
            .iter()
            .any(|v| v.filename == format!("{}.pvx", slug))
        {
            n += 1;
            slug = format!("{}-{}", base, n);
        }
        let meta = VaultMeta {
            name,
            filename: format!("{}.pvx", slug),
            color,
            created_at: chrono::Utc::now().timestamp(),
            is_admin,
        };
        self.vaults.push(meta.clone());
        meta
    }

    pub fn remove(&mut self, filename: &str) {
        self.vaults.retain(|v| v.filename != filename);
    }

    pub fn rename(&mut self, filename: &str, new_name: String) -> bool {
        if let Some(v) = self.vaults.iter_mut().find(|v| v.filename == filename) {
            v.name = new_name;
            true
        } else {
            false
        }
    }

    /// Backward-compat: if the legacy default vault.pvx exists on disk but
    /// isn't tracked in the registry yet (i.e. an existing single-vault user
    /// upgrading to a version with Family Mode), register it automatically
    /// as "My Vault" so it shows up in the picker without any data loss or
    /// required action from the user.
    pub fn ensure_default_registered(&mut self, data_dir: &Path) -> bool {
        let default_path = data_dir.join("vault.pvx");
        if default_path.exists() && !self.vaults.iter().any(|v| v.filename == "vault.pvx") {
            self.vaults.insert(
                0,
                VaultMeta {
                    name: "My Vault".to_string(),
                    filename: "vault.pvx".to_string(),
                    color: "#d4b26a".to_string(),
                    created_at: chrono::Utc::now().timestamp(),
                    is_admin: true,
                },
            );
            return true;
        }
        false
    }
}
