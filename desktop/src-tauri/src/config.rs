// src-tauri/src/config.rs
// Non-sensitive, plaintext application preferences, window/tray behavior,
// zoom level, "always on top", etc.
//
// IMPORTANT: This file NEVER contains vault data, passwords, secrets, or
// anything derived from them. It is intentionally separate from the
// encrypted vault file so that it can be read before unlock (e.g. to
// restore window placement) without weakening the vault's security model.

use serde::{Deserialize, Serialize};
use std::fs;
use std::path::Path;

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct AppConfig {
    /// If true, clicking the window's close (X) button hides the window to
    /// the system tray instead of quitting the app. Only "Quit" (tray menu
    /// or File ▸ Quit) fully exits.
    pub close_to_tray: bool,

    /// If true, the vault is locked (master key zeroized from memory)
    /// whenever the window is hidden, either via the close-to-tray
    /// behavior above or "Hide to Tray" (Ctrl/Cmd+Shift+M). Strongly
    /// recommended; defaults to true.
    pub lock_on_hide: bool,

    /// Whether the window should stay above all other windows.
    pub always_on_top: bool,

    /// Seconds before copied secrets are removed from the clipboard.
    /// 0 means never clear automatically. Clamped to 0 or [1, 600].
    #[serde(default = "default_clipboard_clear_secs")]
    pub clipboard_clear_secs: u64,

    /// UI zoom factor, applied via CSS. Clamped to [0.5, 2.0].
    pub zoom: f64,

    /// Scheduled automatic backup settings. Backups themselves are written
    /// using the vault's internal Seed B (never stored in this file), see
    /// backup_scheduler.rs and the run_backup_now / check_and_run_scheduled_backup
    /// commands.
    #[serde(default)]
    pub backup_schedule: crate::backup_scheduler::BackupScheduleConfig,

    /// Persisted window width in logical pixels. Applied on next launch by
    /// the setup() hook via tauri::Window::set_size. Clamped to [800, 3840].
    #[serde(default = "default_window_width")]
    pub window_width: f64,

    /// Persisted window height in logical pixels. Clamped to [600, 2160].
    #[serde(default = "default_window_height")]
    pub window_height: f64,

    /// If true, the app is registered in the Windows startup list
    /// (HKCU\Software\Microsoft\Windows\CurrentVersion\Run) so it launches
    /// automatically when the user logs in.
    #[serde(default)]
    pub auto_start: bool,

    /// If true, the window is hidden to the system tray immediately on launch
    /// (after applying all other window preferences), the user sees nothing
    /// until they click the tray icon or press the configured shortcut. Only
    /// meaningful when auto_start is also enabled, but works on any launch.
    #[serde(default)]
    pub start_minimized: bool,
}

impl Default for AppConfig {
    fn default() -> Self {
        Self {
            close_to_tray: true,
            lock_on_hide: true,
            always_on_top: false,
            clipboard_clear_secs: default_clipboard_clear_secs(),
            zoom: 1.0,
            backup_schedule: crate::backup_scheduler::BackupScheduleConfig::default(),
            window_width: 1280.0,
            window_height: 800.0,
            auto_start: false,
            start_minimized: false,
        }
    }
}

impl AppConfig {
    /// Load from disk, falling back to defaults if the file is missing,
    /// unreadable, or malformed. Never errors, a bad config file should
    /// never prevent the app (or the vault) from starting.
    pub fn load(path: &Path) -> Self {
        fs::read_to_string(path)
            .ok()
            .and_then(|s| serde_json::from_str::<AppConfig>(&s).ok())
            .unwrap_or_default()
    }

    /// Persist to disk as pretty JSON. Best-effort, failures are
    /// surfaced to the caller but never touch vault state.
    pub fn save(&self, path: &Path) -> std::io::Result<()> {
        let json = serde_json::to_string_pretty(self).unwrap_or_else(|_| "{}".to_string());
        fs::write(path, json)
    }

    /// Returns a copy with all numeric fields clamped to sane ranges.
    pub fn sanitized(mut self) -> Self {
        if !self.zoom.is_finite() {
            self.zoom = 1.0;
        }
        self.zoom = self.zoom.clamp(0.5, 2.0);
        if self.clipboard_clear_secs > 600 {
            self.clipboard_clear_secs = 600;
        }
        if !self.window_width.is_finite() || self.window_width < 800.0 {
            self.window_width = 1280.0;
        }
        if !self.window_height.is_finite() || self.window_height < 600.0 {
            self.window_height = 800.0;
        }
        self.window_width = self.window_width.min(3840.0);
        self.window_height = self.window_height.min(2160.0);
        self
    }
}

fn default_clipboard_clear_secs() -> u64 {
    10
}
fn default_window_width() -> f64 {
    1280.0
}
fn default_window_height() -> f64 {
    800.0
}
