// src-tauri/src/vault/lock.rs
// Auto-lock: vault locks after configurable inactivity.
// Clipboard: copied secrets are cleared after a user-configured delay.

use anyhow::Result;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

// ── Auto-lock ─────────────────────────────────────────────────────────────────

pub struct AutoLock {
    last_activity: Arc<Mutex<Instant>>,
    pub timeout: Duration,
}

impl AutoLock {
    pub fn new(timeout_secs: u64) -> Self {
        Self {
            last_activity: Arc::new(Mutex::new(Instant::now())),
            timeout: Duration::from_secs(timeout_secs),
        }
    }

    pub fn record_activity(&self) {
        if let Ok(mut t) = self.last_activity.lock() {
            *t = Instant::now();
        }
    }

    pub fn should_lock(&self) -> bool {
        if let Ok(t) = self.last_activity.lock() {
            t.elapsed() > self.timeout
        } else {
            true // If lock is poisoned, lock to be safe
        }
    }

    pub fn seconds_until_lock(&self) -> Option<u64> {
        if let Ok(t) = self.last_activity.lock() {
            let elapsed = t.elapsed();
            if elapsed >= self.timeout {
                None
            } else {
                Some((self.timeout - elapsed).as_secs())
            }
        } else {
            None
        }
    }
}

// ── Clipboard manager ─────────────────────────────────────────────────────────

pub struct ClipboardManager {
    clear_delay: Mutex<Duration>,
}

impl ClipboardManager {
    pub fn new(clear_secs: u64) -> Self {
        Self {
            clear_delay: Mutex::new(Duration::from_secs(clear_secs)),
        }
    }

    /// Change the clear delay while the app is running. 0 = never clear.
    pub fn set_clear_secs(&self, clear_secs: u64) {
        if let Ok(mut delay) = self.clear_delay.lock() {
            *delay = Duration::from_secs(clear_secs);
        }
    }

    /// Copy text to clipboard, then remove it after the configured delay.
    /// Uses arboard for cross-platform support. If the user (or another app)
    /// copied something else in the meantime, that newer content is left
    /// alone rather than being wiped by this timer.
    pub fn copy_and_schedule_clear(&self, text: &str) -> Result<()> {
        use arboard::Clipboard;

        let mut cb = Clipboard::new()?;
        cb.set_text(text.to_string())?;

        let delay = self
            .clear_delay
            .lock()
            .map(|d| *d)
            .unwrap_or(Duration::from_secs(10));
        if delay.is_zero() {
            return Ok(());
        }

        let expected = text.to_string();
        std::thread::spawn(move || {
            std::thread::sleep(delay);
            if let Ok(mut cb) = Clipboard::new() {
                let still_ours = cb
                    .get_text()
                    .map(|current| current == expected)
                    .unwrap_or(false);
                if still_ours {
                    let _ = cb.clear();
                }
            }
        });

        Ok(())
    }
}
