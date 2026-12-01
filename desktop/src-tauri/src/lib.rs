// src-tauri/src/lib.rs
// Re-export all modules so the binary and tests can use them.
pub mod access_policy;
pub mod alert;
pub mod analytics;
pub mod auth_chain;
pub mod backup_scheduler;
pub mod config;
pub mod crypto;
pub mod decoy_sync;
pub mod fingerprint;
pub mod import_export;
pub mod passkey;
pub mod password;
pub mod totp;
pub mod vault;
pub mod vault_file;
pub mod vault_registry;
