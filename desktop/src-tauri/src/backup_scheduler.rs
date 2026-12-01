// src-tauri/src/backup_scheduler.rs
// Scheduled automatic backups using the existing BackupSystem.
//
// The scheduler is intentionally simple: on every vault unlock (and on a
// periodic frontend heartbeat) we check whether a backup is due, and if so
// run one synchronously. There is no background thread, Mithrad is a
// single-vault desktop app and the vault must be unlocked to back it up,
// so the unlock event is the natural trigger.
//
// Backup files are written to `output_dir` as
// mithrad-backup-YYYYMMDD-HHMMSS.pvb
// The vault data is re-encrypted with the Seed B key (independent of the
// master password) so a backup does not leak the master password.

use anyhow::{anyhow, Result};
use chrono::{Local, Utc};
use serde::{Deserialize, Serialize};
use std::fs;
use std::path::{Path, PathBuf};

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BackupScheduleConfig {
    /// Whether scheduled backups are enabled.
    pub enabled: bool,
    /// How often to back up (in days). 1 = daily, 7 = weekly, 30 = monthly.
    pub frequency_days: u32,
    /// Directory where backup files are written.
    pub output_dir: String,
    /// Maximum number of backup files to keep. Oldest are pruned first.
    pub max_backups: usize,
    /// Unix timestamp of the last successful backup (0 = never).
    pub last_backup_at: i64,
}

impl Default for BackupScheduleConfig {
    fn default() -> Self {
        Self {
            enabled: false,
            frequency_days: 7,
            output_dir: String::new(), // empty = user hasn't chosen a dir yet
            max_backups: 10,
            last_backup_at: 0,
        }
    }
}

impl BackupScheduleConfig {
    /// Returns true if a backup is due right now.
    pub fn is_due(&self) -> bool {
        if !self.enabled || self.output_dir.is_empty() {
            return false;
        }
        let now = Utc::now().timestamp();
        let elapsed = now - self.last_backup_at;
        elapsed >= (self.frequency_days as i64) * 86_400
    }
}

// ── Backup file management ─────────────────────────────────────────────────────

/// Metadata about a backup file on disk.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct BackupFileInfo {
    pub filename: String,
    pub path: String,
    pub size_bytes: u64,
    pub created_at: i64, // Unix timestamp
}

/// Write raw vault bytes to a timestamped `.pvb` file in `output_dir`.
/// Returns the path written to.
pub fn write_backup_file(output_dir: &str, vault_bytes: &[u8]) -> Result<PathBuf> {
    let dir = Path::new(output_dir);
    if !dir.exists() {
        fs::create_dir_all(dir).map_err(|e| anyhow!("Cannot create backup dir: {}", e))?;
    }

    let timestamp = Local::now().format("%Y%m%d-%H%M%S").to_string();
    let filename = format!("mithrad-backup-{}.pvb", timestamp);
    let path = dir.join(&filename);

    fs::write(&path, vault_bytes).map_err(|e| anyhow!("Failed to write backup: {}", e))?;

    Ok(path)
}

/// List all `.pvb` files in `output_dir`, sorted oldest-first.
pub fn list_backup_files(output_dir: &str) -> Vec<BackupFileInfo> {
    let dir = Path::new(output_dir);
    let mut infos = Vec::new();

    if let Ok(entries) = fs::read_dir(dir) {
        for entry in entries.flatten() {
            let path = entry.path();
            if path.extension().and_then(|e| e.to_str()) != Some("pvb") {
                continue;
            }
            let meta = match fs::metadata(&path) {
                Ok(m) => m,
                Err(_) => continue,
            };
            let created = meta
                .modified()
                .ok()
                .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
                .map(|d| d.as_secs() as i64)
                .unwrap_or(0);

            infos.push(BackupFileInfo {
                filename: path
                    .file_name()
                    .unwrap_or_default()
                    .to_string_lossy()
                    .into_owned(),
                path: path.to_string_lossy().into_owned(),
                size_bytes: meta.len(),
                created_at: created,
            });
        }
    }

    infos.sort_by_key(|f| f.created_at);
    infos
}

/// Delete the oldest backup files, keeping at most `max_keep`.
pub fn prune_old_backups(output_dir: &str, max_keep: usize) {
    let mut files = list_backup_files(output_dir);
    while files.len() > max_keep {
        let oldest = files.remove(0);
        let _ = fs::remove_file(&oldest.path);
    }
}
