// src-tauri/src/alert/mod.rs
// Silent SOS alert via Caps Lock LED blinking.
// No network, no file write, no OS log entry.

use std::thread;
use std::time::Duration;

const DOT_MS: u64 = 150;
const DASH_MS: u64 = 450;
const GAP_MS: u64 = 100;
const WORD_GAP: u64 = 300;

pub struct SilentAlert;

impl SilentAlert {
    /// Blink SOS in Morse: · · ·,,, · · ·
    pub fn sos() {
        let pattern = [
            true, false, true, false, true, // S: · · ·
            false, false, // Letter gap
            true, true, false, true, true, false, true, true, // O:,,,
            false, false, true, false, true, false, true, // S: · · ·
        ];

        for (i, &is_long) in [false, false, false, true, true, true, false, false, false]
            .iter()
            .enumerate()
        {
            Self::set_caps_lock(true);
            thread::sleep(Duration::from_millis(if is_long {
                DASH_MS
            } else {
                DOT_MS
            }));
            Self::set_caps_lock(false);
            if i < 8 {
                thread::sleep(Duration::from_millis(GAP_MS));
            }
        }
    }

    /// Trigger SOS in a background thread (non-blocking).
    pub fn trigger_async() {
        thread::spawn(|| {
            Self::sos();
        });
    }

    #[cfg(target_os = "windows")]
    fn set_caps_lock(on: bool) {
        use std::os::raw::c_int;
        extern "system" {
            fn GetKeyState(nVirtKey: c_int) -> i16;
            fn keybd_event(bVk: u8, bScan: u8, dwFlags: u32, dwExtraInfo: usize);
        }
        const VK_CAPITAL: c_int = 0x14;
        const KEYEVENTF_EXTENDEDKEY: u32 = 1;
        const KEYEVENTF_KEYUP: u32 = 2;
        unsafe {
            let state = GetKeyState(VK_CAPITAL) & 1 != 0;
            if state != on {
                keybd_event(VK_CAPITAL as u8, 0x45, KEYEVENTF_EXTENDEDKEY, 0);
                keybd_event(
                    VK_CAPITAL as u8,
                    0x45,
                    KEYEVENTF_EXTENDEDKEY | KEYEVENTF_KEYUP,
                    0,
                );
            }
        }
    }

    #[cfg(target_os = "linux")]
    fn set_caps_lock(on: bool) {
        // xdotool approach, fallback for Linux
        let state = if on { "on" } else { "off" };
        let _ = std::process::Command::new("xdotool")
            .args(["key", "--clearmodifiers", "Caps_Lock"])
            .output();
    }

    #[cfg(target_os = "macos")]
    fn set_caps_lock(_on: bool) {
        // macOS restricts programmatic Caps Lock toggling; log-only fallback
        // A dedicated Accessibility entitlement is needed for real LED control.
    }

    #[cfg(not(any(target_os = "windows", target_os = "linux", target_os = "macos")))]
    fn set_caps_lock(_on: bool) {}
}
