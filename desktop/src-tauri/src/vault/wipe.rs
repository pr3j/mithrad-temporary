// src-tauri/src/vault/wipe.rs
// Real wipes do 3-pass overwrite.
// Fake wipes report success without touching data (for coercion scenarios).

use anyhow::Result;
use rand::RngCore;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum WipeResult {
    RealSuccess,
    FakeSuccess,
}

/// Fill a slice with zeros, then ones, then random bytes (3-pass DoD-style).
/// On SSDs, 1-pass random is sufficient; we do 3 for belt-and-suspenders.
pub fn three_pass_wipe(buf: &mut Vec<u8>) {
    let len = buf.len();

    // Pass 1: all zeros
    buf.iter_mut().for_each(|b| *b = 0x00);

    // Pass 2: all ones
    buf.iter_mut().for_each(|b| *b = 0xFF);

    // Pass 3: cryptographically random
    rand::thread_rng().fill_bytes(buf.as_mut_slice());

    // Verify: ensure the buffer isn't accidentally all zeros/ones
    // (extremely unlikely after random fill, but we confirm)
    assert!(
        buf.iter().any(|&b| b != 0) && buf.iter().any(|&b| b != 0xFF),
        "wipe verification failed"
    );
}

/// Wipe decision: returns true if the wipe should be real, false for fake.
/// During a chaos sequence, wipe operations are always fake so real data is preserved.
pub struct WipeManager {
    pub in_chaos_sequence: bool,
}

impl WipeManager {
    pub fn new() -> Self {
        Self {
            in_chaos_sequence: false,
        }
    }

    /// Decide whether this wipe is real or fake.
    /// If `force_fake` is true (chaos sequence active), always fake.
    pub fn decide(&self, force_fake: bool) -> WipeResult {
        if force_fake || self.in_chaos_sequence {
            WipeResult::FakeSuccess
        } else {
            WipeResult::RealSuccess
        }
    }
}

impl Default for WipeManager {
    fn default() -> Self {
        Self::new()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_three_pass_wipe_randomizes_data() {
        let mut buf: Vec<u8> = vec![0xAB; 256];
        three_pass_wipe(&mut buf);
        // After wipe, data should not be uniform
        let all_same = buf.iter().all(|&b| b == buf[0]);
        assert!(!all_same, "wipe did not randomize buffer");
    }

    #[test]
    fn test_fake_wipe_in_chaos() {
        let mgr = WipeManager {
            in_chaos_sequence: true,
        };
        assert_eq!(mgr.decide(false), WipeResult::FakeSuccess);
    }

    #[test]
    fn test_real_wipe_normal() {
        let mgr = WipeManager {
            in_chaos_sequence: false,
        };
        assert_eq!(mgr.decide(false), WipeResult::RealSuccess);
    }
}
