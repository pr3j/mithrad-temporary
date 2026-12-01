// src-tauri/src/access_policy.rs
//
// Parental controls / travel mode for a single vault.
//
// These restrictions apply WITHIN an already-unlocked vault, they govern
// which tiers are visible/usable once the master password (and any extra
// auth-chain steps) have already succeeded. This is deliberately different
// from the auth chain: the auth chain controls whether the vault opens at
// all; this controls what an already-authenticated user can currently see,
// which fits a shared-device household scenario (e.g. a family tablet where
// everyone shares one unlock, but the High tier still needs an extra quick
// PIN, or is only visible during certain hours, or is hidden entirely while
// traveling).
//
// Three independent restriction types per tier, all optional:
// • time_window, only accessible during a daily time-of-day window
// • pin, requires a short PIN (separate from the master
// password) once per unlock session
// • travel_hidden, fully hidden until travel mode is turned off
//
// SECURITY NOTE: none of this is a substitute for the master password / auth
// chain. A PIN here is intentionally lighter-weight (still Argon2id-hashed,
// but meant for "don't let the kids casually open the banking tier", not
// "resist a targeted attacker"). The underlying entries remain exactly as
// encrypted as everything else in the tier, these checks just gate the IPC
// layer above the existing tier-key derivation.

use crate::auth_chain::{hash_secret, verify_secret};
use crate::vault::entry::Tier;
use anyhow::{anyhow, Result};
use chrono::Timelike;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TimeWindow {
    /// Minutes since local midnight, 0..1440.
    pub start_minute: u16,
    pub end_minute: u16,
}

impl TimeWindow {
    pub fn validate(&self) -> Result<()> {
        if self.start_minute >= 1440 || self.end_minute >= 1440 {
            return Err(anyhow!("Time window minutes must be 0-1439"));
        }
        if self.start_minute == self.end_minute {
            return Err(anyhow!("Time window cannot have equal start and end"));
        }
        Ok(())
    }

    /// True if the current local time falls inside this window.
    /// Windows that cross midnight (e.g. 22:00-06:00) are handled correctly.
    pub fn is_open_now(&self) -> bool {
        let now = chrono::Local::now();
        let minute_of_day = (now.hour() * 60 + now.minute()) as u16;
        if self.start_minute <= self.end_minute {
            minute_of_day >= self.start_minute && minute_of_day < self.end_minute
        } else {
            minute_of_day >= self.start_minute || minute_of_day < self.end_minute
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct TierPolicy {
    #[serde(default)]
    pub time_window: Option<TimeWindow>,
    #[serde(default)]
    pub pin_hash: Option<String>,
    #[serde(default)]
    pub pin_salt: Option<String>,
    /// Set by travel mode; cleared when travel mode is turned off (or when
    /// travel_mode_until has passed and the frontend/commands notice).
    #[serde(default)]
    pub travel_hidden: bool,
}

impl TierPolicy {
    pub fn has_pin(&self) -> bool {
        self.pin_hash.is_some() && self.pin_salt.is_some()
    }

    pub fn set_pin(&mut self, pin: &str) -> Result<()> {
        if pin.len() < 4 {
            return Err(anyhow!("PIN must be at least 4 characters"));
        }
        let (hash, salt) = hash_secret(pin)?;
        self.pin_hash = Some(hash);
        self.pin_salt = Some(salt);
        Ok(())
    }

    pub fn clear_pin(&mut self) {
        self.pin_hash = None;
        self.pin_salt = None;
    }

    pub fn verify_pin(&self, pin: &str) -> bool {
        match (&self.pin_hash, &self.pin_salt) {
            (Some(hash), Some(salt)) => verify_secret(pin, hash, salt),
            _ => true, // no PIN configured, nothing to verify
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct AccessPolicy {
    /// Indexed by Tier::index(), [Low, Mid, High].
    pub tiers: [TierPolicy; 3],
    /// Unix timestamp after which travel mode auto-clears. None = no
    /// auto-expiry (must be turned off manually).
    #[serde(default)]
    pub travel_mode_until: Option<i64>,
}

impl AccessPolicy {
    pub fn tier(&self, tier: Tier) -> &TierPolicy {
        &self.tiers[tier.index()]
    }

    pub fn tier_mut(&mut self, tier: Tier) -> &mut TierPolicy {
        &mut self.tiers[tier.index()]
    }

    /// Non-mutating check: is this tier currently hidden by travel mode?
    /// If travel_mode_until has passed, treats it as NOT hidden (even though
    /// the stored flag may still say true until expire_travel_mode_if_due()
    /// is next called to physically clear it). This lets read paths use a
    /// cheap &self check without needing mutable access on every read.
    pub fn is_tier_currently_travel_hidden(&self, tier: Tier) -> bool {
        let policy = &self.tiers[tier.index()];
        if !policy.travel_hidden {
            return false;
        }
        match self.travel_mode_until {
            Some(until) => chrono::Utc::now().timestamp() < until,
            None => true, // hidden indefinitely until manually turned off
        }
    }

    /// If travel mode has auto-expired, clear all travel_hidden flags and
    /// the expiry itself. Called defensively before any access check.
    pub fn expire_travel_mode_if_due(&mut self) {
        if let Some(until) = self.travel_mode_until {
            if chrono::Utc::now().timestamp() >= until {
                for t in self.tiers.iter_mut() {
                    t.travel_hidden = false;
                }
                self.travel_mode_until = None;
            }
        }
    }

    /// Enable travel mode for the given tiers. duration_hours = None means
    /// "until manually turned off".
    pub fn enable_travel_mode(&mut self, tiers: &[Tier], duration_hours: Option<u32>) {
        for &t in tiers {
            self.tiers[t.index()].travel_hidden = true;
        }
        self.travel_mode_until =
            duration_hours.map(|h| chrono::Utc::now().timestamp() + (h as i64) * 3600);
    }

    pub fn disable_travel_mode(&mut self) {
        for t in self.tiers.iter_mut() {
            t.travel_hidden = false;
        }
        self.travel_mode_until = None;
    }
}

/// Why a tier is currently inaccessible, returned to the frontend so it can
/// show the right prompt (PIN entry vs. "outside allowed hours" vs. "hidden
/// while traveling") instead of a generic locked error.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub enum AccessDenialReason {
    OutsideTimeWindow { start_minute: u16, end_minute: u16 },
    TravelModeHidden,
    PinRequired,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TierAccessStatus {
    pub accessible: bool,
    pub reason: Option<AccessDenialReason>,
}
