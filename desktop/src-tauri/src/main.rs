// src-tauri/src/main.rs
// Tauri entry point, exposes all IPC commands to the frontend.

#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod access_policy;
mod analytics;
mod auth_chain;
mod backup_scheduler;
mod config;
mod crypto;
mod decoy_sync;
mod fingerprint;
mod import_export;
mod license;
mod passkey;
mod password;
mod sync;
mod totp;
mod vault;
mod vault_file;
mod vault_registry;

use import_export::{
    build_csv_export, build_plain_json_export, parse_1password_1pux_json, parse_1password_csv,
    parse_bitwarden_json, parse_lastpass_csv, parse_mithrad_json, ExportEntry,
};

use crate::vault::Entry;
use std::collections::HashMap;
use std::fs;
use std::path::PathBuf;
use std::sync::{Arc, Mutex};

use anyhow::Result;
use serde::{Deserialize, Serialize};
use tauri::{
    AppHandle, CustomMenuItem, LogicalSize, Manager, Menu, MenuItem, Size, State, Submenu,
    SystemTray, SystemTrayEvent, SystemTrayMenu, SystemTrayMenuItem, WindowEvent,
};
use zeroize::Zeroizing;

use analytics::{build_report, SecurityReport};
use base32;
use config::AppConfig;
use crypto::aes::{EncryptedBlob, VaultCrypto};
use password::{PasswordGenerator, PasswordOptions};
use totp::{parse_otpauth_uri, OtpType, TotpAlgorithm, TotpConfig};
use vault::{
    validate_new_password, Attachment, AutoLock, ChaosStep, ClipboardManager, CustomField,
    CustomFieldType, EntryKind, EntrySummary, HistoryRecord, HistoryValue, Tier, TieredVault,
    TotpConfigData, TotpKind, TrashSummary,
};

// ── App state ─────────────────────────────────────────────────────────────────

struct AppState {
    vault: Option<TieredVault>,
    master_key: Option<Zeroizing<[u8; 32]>>,
    vault_path: PathBuf,
    config: AppConfig,
    config_path: PathBuf,
    /// Installed license file and its last verified status. Verified at
    /// startup and again whenever a license file is activated. Every vault
    /// command is refused while this says unlicensed.
    license_path: PathBuf,
    license: license::LicenseStatus,
    auto_lock: AutoLock,
    clipboard: ClipboardManager,
    pass_gen: PasswordGenerator,
    /// How many auth-chain steps have been successfully verified so far.
    /// 0 = nothing verified (locked). Once this reaches the chain length,
    /// the vault is considered fully unlocked.
    pending_step: usize,
    /// Consecutive failed verification attempts (unlock password OR any
    /// extra auth-chain step). Used for a light in-app throttle, this is
    /// not a substitute for Argon2id's offline-brute-force resistance, just
    /// a deterrent against rapid interactive guessing.
    failed_attempts: u32,
    /// Tiers whose quick-PIN gate (see access_policy.rs) has already been
    /// satisfied during this unlock session. Reset whenever the vault locks
    /// or switches. A tier with no PIN configured doesn't need an entry here.
    pin_verified_tiers: std::collections::HashSet<Tier>,
    /// LAN sync state, None until start_sync_service is called. Wrapped
    /// in its own Arc<Mutex<>> (not just held plainly) because the
    /// background TCP/UDP listener threads spawned by
    /// sync::service::start_background_services need to keep their own
    /// clone of the handle to lock it from a different thread than the
    /// one servicing Tauri commands.
    sync_state: Option<std::sync::Arc<std::sync::Mutex<sync::service::SyncState>>>,
    /// Approved sync queue items that arrived while the vault (or the
    /// item's specific tier) wasn't accessible, so applying them had to
    /// be deferred rather than lost. Drained on the next transition that
    /// could plausibly make one of them applicable again -- see
    /// drain_pending_sync_applies(). Mirrored to disk (see
    /// pending_sync_file_path/persist_pending_sync/
    /// ensure_pending_sync_loaded) so an app restart while something's
    /// pending doesn't lose it -- this used to be in-memory only; fixed
    /// below.
    pending_sync_applies: Vec<sync::queue_item::QueueItem>,
    /// Which vault_path's persisted pending-sync file has already been
    /// loaded into pending_sync_applies this session, so
    /// ensure_pending_sync_loaded only ever reads the file once per
    /// vault (not once per drain call) and a vault switch correctly
    /// re-triggers a load for the newly-selected vault_path.
    pending_sync_loaded_for: Option<PathBuf>,
    /// Approved sync Update items whose target entry had moved (a
    /// different updated_at than the proposing device expected) at
    /// apply time -- see sync/apply.rs's ApplyResult::Conflict. NOT
    /// retried automatically the way pending_sync_applies is: waiting
    /// doesn't resolve a real divergence between two devices' edits the
    /// way it resolves "vault was locked." Sits here until a human picks
    /// a side via resolve_sync_conflict. Mirrored to disk the same way
    /// as pending_sync_applies, same reasoning (payload's already
    /// tier-key ciphertext, safe to store plainly).
    sync_conflicts: Vec<sync::queue_item::QueueItem>,
    /// Same purpose as pending_sync_loaded_for, for sync_conflicts's own
    /// persistence file.
    sync_conflicts_loaded_for: Option<PathBuf>,
    /// Hidden-vault mode (see trigger_wrong_password_hidden): after a wrong
    /// password with a reveal gesture configured, the session swaps to a
    /// fresh, fully-locked, empty decoy vault while the REAL vault file
    /// stays untouched on disk. Only the reveal gesture (or the real
    /// password) gets the user back to the real vault. Persists across
    /// explicit locks within the session; cleared on a fully-successful
    /// unlock or a reveal/restore.
    hidden_session: bool,
}

impl AppState {
    fn new(vault_path: PathBuf, config_path: PathBuf) -> Self {
        let config = AppConfig::load(&config_path);
        let license_path = vault_path
            .parent()
            .map(|dir| dir.join("license.json"))
            .unwrap_or_else(|| PathBuf::from("license.json"));
        let license = license::load_status(&license_path);
        let clipboard_secs = config.clipboard_clear_secs;
        Self {
            vault: None,
            master_key: None,
            vault_path,
            config,
            config_path,
            license_path,
            license,
            auto_lock: AutoLock::new(300), // 5 min default
            clipboard: ClipboardManager::new(clipboard_secs),
            pass_gen: PasswordGenerator::new(),
            pending_step: 0,
            failed_attempts: 0,
            pin_verified_tiers: std::collections::HashSet::new(),
            sync_state: None,
            pending_sync_applies: Vec::new(),
            pending_sync_loaded_for: None,
            sync_conflicts: Vec::new(),
            sync_conflicts_loaded_for: None,
            hidden_session: false,
        }
    }

    /// True once the vault is decrypted AND every step in its auth chain has
    /// been successfully verified. This is the gate every entry/tier command
    /// goes through via vault()/vault_mut()/master_key() below.
    fn is_unlocked(&self) -> bool {
        if !self.license.licensed {
            return false;
        }
        match &self.vault {
            Some(v) => self.master_key.is_some() && self.pending_step >= v.auth_chain.len().max(1),
            None => false,
        }
    }

    /// Raw accessor used ONLY while a multi-step unlock is in progress (the
    /// vault is decrypted but extra auth-chain steps may still be pending).
    /// Never use this outside the auth-chain verification commands, every
    /// other command must go through vault()/vault_mut() so the gate can't
    /// be bypassed.
    fn vault_during_auth(&self) -> Result<&TieredVault, String> {
        self.vault
            .as_ref()
            .ok_or_else(|| "Vault locked".to_string())
    }

    fn vault(&self) -> Result<&TieredVault, String> {
        if !self.is_unlocked() {
            return Err("Vault locked".to_string());
        }
        self.vault
            .as_ref()
            .ok_or_else(|| "Vault locked".to_string())
    }

    fn vault_mut(&mut self) -> Result<&mut TieredVault, String> {
        if !self.is_unlocked() {
            return Err("Vault locked".to_string());
        }
        self.vault
            .as_mut()
            .ok_or_else(|| "Vault locked".to_string())
    }

    fn master_key(&self) -> Result<&[u8; 32], String> {
        if !self.is_unlocked() {
            return Err("Vault locked".to_string());
        }
        self.master_key
            .as_ref()
            .map(|k| &**k) // deref to array, then reference
            .ok_or_else(|| "Vault locked".to_string())
    }

    /// Register a failed verification attempt and sleep briefly (capped at
    /// 4s) before returning, a lightweight deterrent against rapid
    /// interactive brute-forcing of pattern/security-question steps, which
    /// are cheaper to compute than the Argon2id password step.
    fn register_failure(&mut self) {
        self.failed_attempts = self.failed_attempts.saturating_add(1);
        let delay_ms = (self.failed_attempts as u64 * 400).min(4000);
        std::thread::sleep(std::time::Duration::from_millis(delay_ms));
    }

    fn register_success(&mut self) {
        self.failed_attempts = 0;
    }

    /// Save the vault: master salt (32 bytes plaintext) + encrypted body.
    fn save(&self) -> Result<(), String> {
        let key = self.master_key()?;
        let vault = self.vault()?;
        let blob = TieredVault::serialize_and_encrypt(vault, key).map_err(|e| e.to_string())?;

        let out = vault_file::build(
            &vault.master_salt,
            &vault.emergency_blob,
            &vault.passkey_config,
            &vault.duress_config,
            &vault.gesture_config,
            &blob,
        );
        fs::write(&self.vault_path, &out).map_err(|e| e.to_string())?;

        // Keep the separate decoy store in sync with whatever's currently
        // tagged is_decoy, this is what makes the duress trigger work
        // without needing the real key at the moment it fires.
        let _ =
            decoy_sync::sync_from_real_vault(&self.vault_path, &vault.slots, &vault.duress_config);

        Ok(())
    }

    /// Where the pending-sync-applies list gets mirrored to disk: a
    /// sibling file next to the vault, not inside it. Deliberately a
    /// SEPARATE file rather than folding this into the vault file itself
    /// -- the whole reason items end up in this list is that the vault
    /// is locked (no master key available), so anything that requires
    /// `save()` (which needs the master key) is unusable exactly when
    /// this needs to write. Safe to store as plain JSON, unencrypted at
    /// this layer: QueueItem's `encrypted_payload` is already ciphertext
    /// under the target tier's own key (see queue_item.rs) -- this file
    /// never holds anything that isn't already protected.
    fn pending_sync_file_path(&self) -> PathBuf {
        let mut s = self.vault_path.as_os_str().to_os_string();
        s.push(".pending-sync.json");
        PathBuf::from(s)
    }

    /// Writes the current pending_sync_applies list to disk, overwriting
    /// whatever was there. Called after every change to the list (an
    /// item queued, or the list re-partitioned by a drain) so the file
    /// never drifts out of sync with memory. Best-effort: a write
    /// failure here (e.g. a read-only filesystem) is swallowed, same as
    /// this project's established pattern for background/non-interactive
    /// paths with no UI to surface an error to -- it just means this
    /// specific durability improvement silently doesn't apply for that
    /// session, not that anything already-applied is lost.
    fn persist_pending_sync(&self) {
        let path = self.pending_sync_file_path();
        if self.pending_sync_applies.is_empty() {
            // Nothing pending -- remove a stale file from a previous
            // session rather than leave it around to be (harmlessly, but
            // pointlessly) reloaded next launch. Ignore a missing file.
            let _ = fs::remove_file(&path);
            return;
        }
        if let Ok(json) = serde_json::to_string(&self.pending_sync_applies) {
            let _ = fs::write(&path, json);
        }
    }

    /// Loads any pending-sync items persisted from a previous session for
    /// the CURRENT vault_path, exactly once per vault_path (tracked via
    /// pending_sync_loaded_for) -- not once per call, since this is
    /// called from both apply_approved_queue_item_to_vault and
    /// drain_pending_sync_applies and needs to be cheap. A vault switch
    /// changes vault_path, which naturally invalidates the loaded-for
    /// check and triggers a fresh load for the newly-selected vault on
    /// its own next access. Missing file or a parse failure is treated as
    /// "nothing to load" (e.g. a fresh vault, or a version-mismatch after
    /// this field's format changes), not an error -- there's no UI to
    /// report either to at this layer.
    fn ensure_pending_sync_loaded(&mut self) {
        if self.pending_sync_loaded_for.as_ref() == Some(&self.vault_path) {
            return;
        }
        self.pending_sync_loaded_for = Some(self.vault_path.clone());

        let path = self.pending_sync_file_path();
        let Ok(json) = fs::read_to_string(&path) else {
            return;
        };
        let Ok(loaded): Result<Vec<sync::queue_item::QueueItem>, _> = serde_json::from_str(&json)
        else {
            return;
        };
        for item in loaded {
            if !self.pending_sync_applies.iter().any(|q| q.id == item.id) {
                self.pending_sync_applies.push(item);
            }
        }
    }

    /// Sibling file for sync_conflicts, same reasoning as
    /// pending_sync_file_path (a distinct suffix, so the two never
    /// collide on the same vault_path).
    fn sync_conflicts_file_path(&self) -> PathBuf {
        let mut s = self.vault_path.as_os_str().to_os_string();
        s.push(".sync-conflicts.json");
        PathBuf::from(s)
    }

    /// Same shape as persist_pending_sync, for sync_conflicts.
    fn persist_sync_conflicts(&self) {
        let path = self.sync_conflicts_file_path();
        if self.sync_conflicts.is_empty() {
            let _ = fs::remove_file(&path);
            return;
        }
        if let Ok(json) = serde_json::to_string(&self.sync_conflicts) {
            let _ = fs::write(&path, json);
        }
    }

    /// Same shape as ensure_pending_sync_loaded, for sync_conflicts.
    fn ensure_sync_conflicts_loaded(&mut self) {
        if self.sync_conflicts_loaded_for.as_ref() == Some(&self.vault_path) {
            return;
        }
        self.sync_conflicts_loaded_for = Some(self.vault_path.clone());

        let path = self.sync_conflicts_file_path();
        let Ok(json) = fs::read_to_string(&path) else {
            return;
        };
        let Ok(loaded): Result<Vec<sync::queue_item::QueueItem>, _> = serde_json::from_str(&json)
        else {
            return;
        };
        for item in loaded {
            if !self.sync_conflicts.iter().any(|q| q.id == item.id) {
                self.sync_conflicts.push(item);
            }
        }
    }

    /// Records a newly-detected sync conflict (see SyncApplyOutcome::
    /// Conflict) for later human review, deduping by item id and
    /// persisting to disk immediately -- mirrors the dedupe-and-persist
    /// discipline already used for pending_sync_applies. Called from
    /// both the first-attempt path (apply_approved_queue_item_to_vault)
    /// and the retry path (drain_pending_sync_applies), so, like
    /// try_apply_sync_item, the two can't diverge in how a conflict gets
    /// recorded.
    fn queue_sync_conflict(&mut self, item: sync::queue_item::QueueItem) {
        self.ensure_sync_conflicts_loaded();
        if !self.sync_conflicts.iter().any(|q| q.id == item.id) {
            self.sync_conflicts.push(item);
            self.persist_sync_conflicts();
        }
    }

    /// Checks the access policy for a tier: travel-mode hiding, time-window
    /// restriction, and PIN gate (in that order). Returns a machine-parseable
    /// error string the frontend recognizes:
    /// "TRAVEL_MODE_HIDDEN"
    /// "OUTSIDE_TIME_WINDOW:<start_minute>:<end_minute>"
    /// "PIN_REQUIRED"
    /// Any other error string is a generic failure (vault locked, etc).
    fn assert_tier_accessible(&self, tier: Tier) -> Result<(), String> {
        let vault = self.vault()?; // already enforces full unlock
        let policy = vault.access_policy.tier(tier);

        if vault.access_policy.is_tier_currently_travel_hidden(tier) {
            return Err("TRAVEL_MODE_HIDDEN".to_string());
        }
        if let Some(window) = &policy.time_window {
            if !window.is_open_now() {
                return Err(format!(
                    "OUTSIDE_TIME_WINDOW:{}:{}",
                    window.start_minute, window.end_minute
                ));
            }
        }
        if policy.has_pin() && !self.pin_verified_tiers.contains(&tier) {
            return Err("PIN_REQUIRED".to_string());
        }
        Ok(())
    }

    /// Tier key for a given logical tier, derived from the current master key.
    /// Enforces the tier's access policy first, this is the single choke
    /// point every entry-secret-revealing command passes through.
    fn tier_key(&self, tier: Tier) -> Result<[u8; 32], String> {
        self.assert_tier_accessible(tier)?;
        let master_key = *self.master_key()?;
        let vault = self.vault()?;
        let salt = vault.tier_cfg[tier.index()].salt;
        Ok(*TieredVault::derive_tier_key(&master_key, &salt))
    }

    /// Lock the vault: zeroize the master key, drop the in-memory vault, and
    /// reset the auth-chain progress so the next unlock starts from step 0.
    /// Also clears any PIN-gated tiers unlocked this session, a fresh
    /// unlock always starts with no tiers PIN-verified.
    /// No-op (returns false) if already locked.
    fn lock_now(&mut self) -> bool {
        let was_unlocked = self.is_unlocked();
        if let Some(mut key) = self.master_key.take() {
            use zeroize::Zeroize;
            key.zeroize();
        }
        self.vault = None;
        self.pending_step = 0;
        self.pin_verified_tiers.clear();
        // A locked vault shows the normal unlock screen again; hidden mode
        // re-arms itself from the next wrong password (the gesture check
        // reads the file header, so it works from any locked state).
        self.hidden_session = false;
        was_unlocked
    }
}

type SharedState = Mutex<AppState>;

/// Refuse a command once the idle timeout has elapsed, and actually lock the
/// vault while we're at it. The old per-command check only returned an
/// "Auto-locked" error: the Rust session stayed decrypted, the UI was never
/// told, and the screen just stopped working (tiers wouldn't load, the Trash
/// stayed empty) until the app was restarted. Locking and emitting here makes
/// the command failure and the UI transition the same event.
fn auto_lock_gate(st: &mut AppState, app: &AppHandle) -> Result<(), String> {
    if st.is_unlocked() && st.auto_lock.should_lock() {
        st.lock_now();
        let _ = app.emit_all("vault-locked", ());
        return Err("Vault locked after inactivity".to_string());
    }
    Ok(())
}

/// Lock the vault in the background the moment the idle timeout elapses,
/// instead of waiting for the user's next command to discover it. Without
/// this, an idle unlocked vault keeps its master key in memory until the user
/// touches a control, and the first touch either silently fails or shows an
/// "Auto-locked" error on a screen that still looks unlocked.
fn auto_lock_monitor(app_handle: tauri::AppHandle) {
    loop {
        std::thread::sleep(std::time::Duration::from_secs(1));
        let state: State<SharedState> = app_handle.state();
        let locked = {
            let mut st = match state.lock() {
                Ok(st) => st,
                Err(_) => continue,
            };
            if st.is_unlocked() && st.auto_lock.should_lock() {
                st.lock_now();
                true
            } else {
                false
            }
        };
        if locked {
            let _ = app_handle.emit_all("vault-locked", ());
        }
    }
}

// ── Vault file commands ────────────────────────────────────────────────────────

#[tauri::command]
fn vault_exists(state: State<SharedState>) -> bool {
    let st = state.lock().unwrap();
    st.vault_path.exists()
}

// License commands
//
// A license is a signed file, never a typed key. It is checked once at startup
// and stored in the app data directory. There is deliberately no command to
// remove or downgrade it.

#[tauri::command]
fn license_status(state: State<SharedState>) -> license::LicenseStatus {
    state.lock().unwrap().license.clone()
}

#[tauri::command]
fn activate_license(path: String, state: State<SharedState>) -> Result<license::LicenseStatus, String> {
    let source = PathBuf::from(&path);
    let metadata = fs::metadata(&source).map_err(|_| "unreadable_license_file".to_string())?;
    if !metadata.is_file() {
        return Err("unreadable_license_file".to_string());
    }
    if metadata.len() > 128 * 1024 {
        return Err("invalid_license_file".to_string());
    }

    let raw = fs::read(&source).map_err(|_| "unreadable_license_file".to_string())?;
    let text = std::str::from_utf8(&raw)
        .map_err(|_| "invalid_license_file".to_string())?
        .to_string();

    let license = license::verify_license_with_key(&text, license::PUBLIC_KEY_B64)?;
    license.validate_for_app()?;

    let mut st = state.lock().unwrap();
    if st.license.licensed {
        return Ok(st.license.clone());
    }

    fs::write(&st.license_path, &raw).map_err(|_| "license_write_failed".to_string())?;
    st.license = license::LicenseStatus::active(&license);
    Ok(st.license.clone())
}

#[derive(Serialize)]
struct CreateResult {
    seed_b_hex: String,
}

#[tauri::command]
fn create_vault(
    password: String,
    chaos_sequence: Vec<ChaosStep>,
    state: State<SharedState>,
) -> Result<CreateResult, String> {
    validate_new_password(&password).map_err(|e| e.to_string())?;

    let mut st = state.lock().unwrap();
    if !st.license.licensed {
        return Err("LICENSE_REQUIRED".to_string());
    }

    let (new_vault, _blob) =
        TieredVault::new(&password, chaos_sequence).map_err(|e| e.to_string())?;

    // Seed B lives inside the vault itself (see TieredVault::seed_b) so that
    // scheduled backups can use it later without re-prompting the user. We
    // show it once now for the user's own offline records.
    let backup_sys = vault::BackupSystem::new(new_vault.seed_b);
    let seed_b_hex = backup_sys.export_seed_b_hex().clone().to_string();

    let master_key = TieredVault::derive_master_key(&password, &new_vault.master_salt)
        .map_err(|e| e.to_string())?;

    let chain_len = new_vault.auth_chain.len().max(1);
    st.vault = Some(new_vault);
    st.master_key = Some(master_key);
    st.pending_step = chain_len; // newly-created vault always starts with just the password step
    st.save()?;
    st.auto_lock.record_activity();
    st.register_success();

    Ok(CreateResult { seed_b_hex })
}

/// What the frontend sees after submitting a password or auth-step answer.
#[derive(Serialize)]
struct UnlockProgress {
    fully_unlocked: bool,
    /// Present only when more steps remain. Never includes hashes/secrets.
    next_step: Option<auth_chain::StepInfo>,
    /// True when this response put the app into hidden-vault mode (a wrong
    /// password with a reveal gesture configured): the session is now a
    /// fresh, fully-locked, empty decoy vault. The frontend shows an empty
    /// vault whose only way forward is the reveal gesture.
    hidden: bool,
    /// True when the duress suffix fired and the real vault (and every
    /// shadow of it) was permanently deleted. The frontend resets to the
    /// first-launch setup flow, from the user's perspective Mithrad has
    /// simply been wiped and is brand new.
    wiped: bool,
}

#[tauri::command]
fn unlock_vault(password: String, state: State<SharedState>) -> Result<UnlockProgress, String> {
    let mut st = state.lock().unwrap();
    if !st.license.licensed {
        return Err("LICENSE_REQUIRED".to_string());
    }

    let raw = fs::read(&st.vault_path).map_err(|e| format!("Cannot read vault file: {}", e))?;

    let parsed = vault_file::parse(&raw);

    // DURESS WORD check runs FIRST, before password verification and
    // before wrong-password handling. The configured word fires no matter
    // where it appears in the input (start, middle, or end) and no matter
    // what surrounds it, exactly as long as it appears as a standalone
    // word. Everything except the word itself must be the REAL master
    // password: the sequence's tier wipes need actual key material to
    // destroy data irreversibly. Checked before any normal password
    // verification, so a duress attempt never touches the wrong-password
    // bookkeeping (failed-attempt counter, backoff delay).
    if let vault_file::ParseOutcome::V4(ref p) = parsed {
        if let Some(duress) = &p.duress_config {
            if let Some(word) = duress.match_word(&password) {
                let remaining = duress.remove_word(&password, &word);
                return trigger_duress_sequence(&mut st, remaining);
            }
        }
    }

    // Reveal-gesture check: the gesture (typed or drawn into the normal
    // unlock field) restores the hidden vault in ONE step, the master key
    // is reconstructed from the gesture alone via the wrapped blob in the
    // clear header. A configured gesture can never contain the duress word
    // (config-time rule), so an input can't be both; ordering after the
    // duress check is therefore safe.
    if let vault_file::ParseOutcome::V4(ref p) = parsed {
        if let Some(gesture) = &p.gesture_config {
            if gesture.matches(&password) {
                return trigger_gesture_reveal(&mut st, gesture, &password);
            }
        }
    }

    let (master_salt, body) = match parsed {
        vault_file::ParseOutcome::V4(p) => (p.master_salt, p.body),
        vault_file::ParseOutcome::V3 {
            master_salt, body, ..
        } => (master_salt, body),
        vault_file::ParseOutcome::LegacyV2 {
            master_salt, body, ..
        } => (master_salt, body),
        vault_file::ParseOutcome::LegacyV1 { master_salt, body } => (master_salt, body),
        vault_file::ParseOutcome::SuperLegacyUnsupported => {
            return Err("Your vault was created with an older version of Mithrad \
 that used a different file format. Please delete the vault file \
 and create a new one. The vault file is at: \
 <AppData>/Mithrad/vault.pvx"
                .to_string());
        }
        vault_file::ParseOutcome::TooSmall => {
            return Err(
                "Vault file is corrupted or too small. Delete it and create a new vault."
                    .to_string(),
            );
        }
    };

    let master_key = match TieredVault::derive_master_key(&password, &master_salt) {
        Ok(k) => k,
        Err(_) => {
            st.register_failure();
            return wrong_password_outcome(&mut st);
        }
    };

    let vault = match TieredVault::decrypt_and_deserialize(&body, &*master_key) {
        Ok(v) => v,
        Err(_) => {
            st.register_failure();
            return wrong_password_outcome(&mut st);
        }
    };

    let chain_len = vault.auth_chain.len().max(1);
    let next_info = if chain_len > 1 {
        vault.auth_chain.step_info().get(1).cloned()
    } else {
        None
    };

    st.vault = Some(vault);
    st.master_key = Some(master_key);
    st.pending_step = 1; // step 0 (password) just succeeded
    st.auto_lock.record_activity();
    st.register_success();

    let fully_unlocked = chain_len <= 1;
    if fully_unlocked {
        // A fully-successful unlock ends any hidden-mode session.
        st.hidden_session = false;
        // Retry any sync approvals that arrived while the vault was
        // locked -- see drain_pending_sync_applies's doc comment.
        drain_pending_sync_applies(&mut st);
    }

    Ok(UnlockProgress {
        fully_unlocked,
        next_step: next_info,
        hidden: false,
        wiped: false,
    })
}

/// Submit the answer for the current pending auth-chain step (pattern,
/// security question, or an additional password). Must be called after
/// unlock_vault when its response indicated fully_unlocked: false.
#[tauri::command]
fn verify_auth_step(answer: String, state: State<SharedState>) -> Result<UnlockProgress, String> {
    let mut st = state.lock().unwrap();

    let chain_len = {
        let vault = st.vault_during_auth()?;
        vault.auth_chain.len().max(1)
    };

    if st.pending_step >= chain_len {
        // Already fully unlocked, nothing to do.
        return Ok(UnlockProgress {
            fully_unlocked: true,
            next_step: None,
            hidden: false,
            wiped: false,
        });
    }

    let step_ok = {
        let vault = st.vault_during_auth()?;
        let step = vault
            .auth_chain
            .steps
            .get(st.pending_step)
            .ok_or("Auth failed")?;
        step.verify(&answer).is_ok()
    };

    if !step_ok {
        st.register_failure();
        return Err("Auth failed".to_string());
    }

    st.pending_step += 1;
    st.register_success();
    st.auto_lock.record_activity();

    let fully_unlocked = st.pending_step >= chain_len;
    let next_info = if !fully_unlocked {
        let vault = st.vault_during_auth()?;
        vault.auth_chain.step_info().get(st.pending_step).cloned()
    } else {
        None
    };

    if fully_unlocked {
        // A fully-successful unlock ends any hidden-mode session.
        st.hidden_session = false;
        // Retry any sync approvals that arrived while the vault was
        // locked -- see drain_pending_sync_applies's doc comment.
        drain_pending_sync_applies(&mut st);
    }

    Ok(UnlockProgress {
        fully_unlocked,
        next_step: next_info,
        hidden: false,
        wiped: false,
    })
}

#[tauri::command]
fn lock_vault(state: State<SharedState>) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    st.lock_now();
    Ok(())
}

// ── App config (non-sensitive UI/window preferences) ───────────────────────────

#[tauri::command]
fn get_app_config(state: State<SharedState>) -> AppConfig {
    state.lock().unwrap().config.clone()
}

#[tauri::command]
fn set_app_config(
    new_config: AppConfig,
    app: AppHandle,
    state: State<SharedState>,
) -> Result<(), String> {
    let always_on_top: bool;
    let old_auto_start: bool;
    {
        let mut st = state.lock().unwrap();
        old_auto_start = st.config.auto_start;
        let sanitized = new_config.sanitized();
        sanitized.save(&st.config_path).map_err(|e| e.to_string())?;
        st.config = sanitized;
        st.clipboard.set_clear_secs(st.config.clipboard_clear_secs);
        always_on_top = st.config.always_on_top;
        if st.config.auto_start != old_auto_start {
            update_auto_start_registry(st.config.auto_start)?;
        }
    }
    // Apply the window flag right away so the checkbox and the real window
    // can never drift apart. This runs even when always_on_top is false,
    // which is exactly the case the old code missed (it only applied true
    // at startup, never false during a session).
    if let Some(window) = app.get_window("main") {
        let _ = window.set_always_on_top(always_on_top);
    }
    Ok(())
}

// ── Open URL in the user's default browser ─────────────────────────────────────
//
// Used for the "Launch website" action on vault entries, and for Help-menu
// links. Only http/https URLs are ever opened, this is the one place the
// app talks to the outside world, and it does so via the OS's own browser,
// never via an in-app network request, so the vault itself stays fully
// offline. Any other scheme (file://, javascript:, custom://, etc.) is
// rejected to prevent local-file or code-execution tricks via a malicious
// "URL" field on an entry.
#[tauri::command]
fn open_url(url: String) -> Result<(), String> {
    let trimmed = url.trim();
    let lower = trimmed.to_ascii_lowercase();
    if !(lower.starts_with("http://") || lower.starts_with("https://")) {
        return Err("Only http:// and https:// links can be opened.".to_string());
    }
    open::that(trimmed).map_err(|e| format!("Failed to open browser: {}", e))
}

// ── Window / tray behavior ──────────────────────────────────────────────────────

/// Hide the main window to the system tray. If `lock_on_hide` is enabled,
/// also locks the vault (zeroizes the master key) before hiding, so a
/// minimized/tray-hidden app never holds an unlocked vault in memory
/// against the user's wishes.
#[tauri::command]
fn hide_to_tray(app: AppHandle, state: State<SharedState>) -> Result<(), String> {
    hide_window_and_maybe_lock(&app, &state);
    Ok(())
}

#[tauri::command]
fn toggle_always_on_top(app: AppHandle, state: State<SharedState>) -> Result<bool, String> {
    let mut st = state.lock().unwrap();
    let new_val = !st.config.always_on_top;
    st.config.always_on_top = new_val;
    st.config
        .clone()
        .save(&st.config_path)
        .map_err(|e| e.to_string())?;
    if let Some(window) = app.get_window("main") {
        window
            .set_always_on_top(new_val)
            .map_err(|e| e.to_string())?;
    }
    Ok(new_val)
}

/// Explicit setter used by the Settings toggle. Unlike toggle_always_on_top
/// (which flips whatever is stored and is meant for the menu shortcut),
/// this sets the exact value the user picked, so a single click can never
/// end up inverted by a double write from the frontend.
#[tauri::command]
fn set_always_on_top(
    enabled: bool,
    app: AppHandle,
    state: State<SharedState>,
) -> Result<bool, String> {
    let mut st = state.lock().unwrap();
    st.config.always_on_top = enabled;
    st.config
        .clone()
        .save(&st.config_path)
        .map_err(|e| e.to_string())?;
    if let Some(window) = app.get_window("main") {
        window
            .set_always_on_top(enabled)
            .map_err(|e| e.to_string())?;
    }
    Ok(enabled)
}

#[tauri::command]
fn toggle_fullscreen(app: AppHandle) -> Result<bool, String> {
    if let Some(window) = app.get_window("main") {
        let is_fs = window.is_fullscreen().map_err(|e| e.to_string())?;
        window.set_fullscreen(!is_fs).map_err(|e| e.to_string())?;
        return Ok(!is_fs);
    }
    Err("Main window not found".to_string())
}

/// Set the main window to a specific logical pixel size and persist to config.
#[tauri::command]
fn set_window_size(
    width: f64,
    height: f64,
    app: AppHandle,
    state: State<SharedState>,
) -> Result<(), String> {
    if let Some(window) = app.get_window("main") {
        window
            .set_size(Size::Logical(LogicalSize { width, height }))
            .map_err(|e| e.to_string())?;
    }
    let mut st = state.lock().unwrap();
    st.config.window_width = width;
    st.config.window_height = height;
    st.config
        .clone()
        .save(&st.config_path)
        .map_err(|e| e.to_string())
}

/// Enable or disable Windows auto-start (HKCU registry Run key) and persist
/// the preference to the app config.
#[tauri::command]
fn set_auto_start(enabled: bool, state: State<SharedState>) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    st.config.auto_start = enabled;
    st.config
        .clone()
        .save(&st.config_path)
        .map_err(|e| e.to_string())?;
    drop(st);
    update_auto_start_registry(enabled)
}

/// The value name this app uses under the HKCU Run key, and the key itself.
#[cfg(target_os = "windows")]
const AUTO_START_RUN_KEY: &str = "Software\\Microsoft\\Windows\\CurrentVersion\\Run";
#[cfg(target_os = "windows")]
const AUTO_START_VALUE_NAME: &str = "Mithrad";

/// Current executable path as it must appear in the Run key. Quoted so that
/// install locations containing spaces ("C:\Program Files\Mithrad\...",
/// "D:\My Projects\...") still resolve to the right binary, an unquoted
/// path with spaces is mis-parsed by Windows at login and silently fails
/// to launch (or launches the wrong thing).
#[cfg(target_os = "windows")]
fn auto_start_command() -> Result<String, String> {
    let exe_path = std::env::current_exe().map_err(|e| e.to_string())?;
    Ok(format!("\"{}\"", exe_path.to_string_lossy()))
}

/// Enable or disable Windows auto-start (HKCU Run key) and persist
/// the preference to the app config.
#[cfg(target_os = "windows")]
fn update_auto_start_registry(enabled: bool) -> Result<(), String> {
    use winreg::enums::*;
    use winreg::RegKey;

    let hkcu = RegKey::predef(HKEY_CURRENT_USER);
    let run_key = hkcu
        .open_subkey_with_flags(AUTO_START_RUN_KEY, KEY_SET_VALUE)
        .map_err(|e| format!("Failed to open Run key: {}", e))?;

    if enabled {
        let cmd = auto_start_command()?;
        run_key
            .set_value(AUTO_START_VALUE_NAME, &cmd)
            .map_err(|e| format!("Failed to set auto-start: {}", e))?;
    } else {
        // Removing a value that doesn't exist is not an error from the
        // user's point of view, the desired end state is simply reached.
        match run_key.delete_value(AUTO_START_VALUE_NAME) {
            Ok(()) => {}
            Err(ref e) if e.kind() == std::io::ErrorKind::NotFound => {}
            Err(e) => return Err(format!("Failed to remove auto-start: {}", e)),
        }
    }
    Ok(())
}

/// Re-point the Run key at THIS binary if the stored command is stale,
/// i.e. the app was moved/renamed/rebuilt in a new location since the last
/// time auto-start was toggled. Without this, a relocated install keeps a
/// Run entry pointing at the old (now missing) exe and Windows silently
/// fails to launch it at login while Settings still claims auto-start is on.
/// Runs once at every startup while auto_start is enabled; failures are
/// non-fatal (never block the vault from opening).
#[cfg(target_os = "windows")]
fn ensure_auto_start_registry(enabled: bool) {
    if !enabled {
        return;
    }
    let desired = match auto_start_command() {
        Ok(c) => c,
        Err(_) => return, // couldn't resolve own exe path, nothing to do
    };
    let stored = match winreg::RegKey::predef(winreg::enums::HKEY_CURRENT_USER)
        .open_subkey(AUTO_START_RUN_KEY)
        .and_then(|k| k.get_value::<String, _>(AUTO_START_VALUE_NAME))
    {
        Ok(v) => Some(v),
        Err(ref e) if e.kind() == std::io::ErrorKind::NotFound => None,
        Err(_) => return, // can't read the key, don't touch it
    };
    if stored.as_deref() != Some(desired.as_str()) {
        let _ = update_auto_start_registry(true);
    }
}

#[cfg(not(target_os = "windows"))]
fn update_auto_start_registry(_enabled: bool) -> Result<(), String> {
    // Auto-start via registry is Windows-only.
    Ok(())
}

#[cfg(not(target_os = "windows"))]
fn ensure_auto_start_registry(_enabled: bool) {}

/// Set the system tray icon, the small icon shown in the OS notification
/// area / system tray. Since the new logo there is ONE icon for every
/// theme (the transparent mark reads fine on both light and dark tray
/// backgrounds), so the `theme` parameter is kept only for IPC
/// compatibility with the frontend and is deliberately ignored.
#[tauri::command]
fn set_tray_icon(theme: String, app: AppHandle) -> Result<(), String> {
    let _ = theme; // single icon for all themes, see comment above
    let icon_bytes: &[u8] = include_bytes!("../icons/icon.png");
    let img = image::load_from_memory(icon_bytes).map_err(|e| e.to_string())?;
    let rgba = img.to_rgba8();
    let (w, h) = rgba.dimensions();
    let icon = tauri::Icon::Rgba {
        rgba: rgba.into_raw(),
        width: w,
        height: h,
    };
    app.tray_handle()
        .set_icon(icon)
        .map_err(|e| e.to_string())?;
    Ok(())
}

/// Change the master password: re-encrypts every tier's entries with new
/// tier keys derived from the new master key. Preserves chaos slot_map.
#[tauri::command]
fn change_master_password(
    old_password: String,
    new_password: String,
    rotate_tier_salts: bool,
    state: State<SharedState>,
) -> Result<(), String> {
    validate_new_password(&new_password).map_err(|e| e.to_string())?;

    let mut st = state.lock().unwrap();

    let vault = st.vault()?;
    let check_key = TieredVault::derive_master_key(&old_password, &vault.master_salt)
        .map_err(|e| e.to_string())?;
    let current_key = *st.master_key()?;
    if *check_key != current_key {
        return Err("Current password is incorrect".to_string());
    }

    let old_master_key = current_key;
    let result = st
        .vault_mut()?
        .rekey(&old_master_key, &new_password, rotate_tier_salts)
        .map_err(|e| e.to_string())?;

    st.master_key = Some(result.new_master_key);
    st.save()?;
    Ok(())
}

// ── Multi-step auth chain management ────────────────────────────────────────────
// All commands below require the vault to be FULLY unlocked (every existing
// step already verified), you must prove you already have access before you
// can add, remove, or inspect additional gates.

#[tauri::command]
fn list_auth_steps(state: State<SharedState>) -> Result<Vec<auth_chain::StepInfo>, String> {
    let st = state.lock().unwrap();
    Ok(st.vault()?.auth_chain.step_info())
}

#[tauri::command]
fn add_password_step(password: String, state: State<SharedState>) -> Result<(), String> {
    validate_new_password(&password).map_err(|e| e.to_string())?;
    let mut st = state.lock().unwrap();
    let step = auth_chain::AuthStep::new_password(&password).map_err(|e| e.to_string())?;
    st.vault_mut()?.auth_chain.push(step);
    st.pending_step += 1; // the chain just grew by one; we're still fully unlocked
    st.save()
}

#[tauri::command]
fn add_pattern_step(pattern: String, state: State<SharedState>) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    let step = auth_chain::AuthStep::new_pattern(&pattern).map_err(|e| e.to_string())?;
    st.vault_mut()?.auth_chain.push(step);
    st.pending_step += 1;
    st.save()
}

#[tauri::command]
fn add_security_question_step(
    question: String,
    answer: String,
    state: State<SharedState>,
) -> Result<(), String> {
    if question.trim().is_empty() {
        return Err("Question cannot be empty".to_string());
    }
    if answer.trim().is_empty() {
        return Err("Answer cannot be empty".to_string());
    }
    let mut st = state.lock().unwrap();
    let step = auth_chain::AuthStep::new_security_question(&question, &answer)
        .map_err(|e| e.to_string())?;
    st.vault_mut()?.auth_chain.push(step);
    st.pending_step += 1;
    st.save()
}

#[tauri::command]
fn remove_auth_step(index: usize, state: State<SharedState>) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    st.vault_mut()?
        .auth_chain
        .remove(index)
        .map_err(|e| e.to_string())?;
    // The chain shrank by one; pending_step was at the old (larger) length,
    // so clamp it back down to stay consistent with is_unlocked()'s check.
    let new_len = st.vault()?.auth_chain.len().max(1);
    if st.pending_step > new_len {
        st.pending_step = new_len;
    }
    st.save()
}

// ── Emergency access (Shamir secret sharing) ────────────────────────────────────

#[derive(Serialize)]
struct EmergencySetupResult {
    shares: Vec<String>,
    threshold: u8,
    total: u8,
}

/// Set up (or replace) emergency recovery. Generates `total` shares of which
/// any `threshold` can recover the vault. Shares are returned ONCE, Mithrad
/// never stores them. The caller must be fully unlocked.
#[tauri::command]
fn setup_emergency_access(
    threshold: u8,
    total: u8,
    state: State<SharedState>,
) -> Result<EmergencySetupResult, String> {
    if threshold < 2 || total < threshold || total > 10 {
        return Err(
            "Threshold must be at least 2, and at most equal to the total (max 10 shares)."
                .to_string(),
        );
    }
    let mut st = state.lock().unwrap();
    let master_key = *st.master_key()?;

    let (blob, shares) = auth_chain::EmergencyBlob::create(&master_key, threshold, total)
        .map_err(|e| e.to_string())?;

    st.vault_mut()?.emergency_blob = Some(blob);
    st.save()?;

    Ok(EmergencySetupResult {
        shares: shares.into_iter().map(|s| s.0).collect(),
        threshold,
        total,
    })
}

#[tauri::command]
fn clear_emergency_access(state: State<SharedState>) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    st.vault_mut()?.emergency_blob = None;
    st.save()
}

/// Configures (or replaces) the covert duress suffix, see
/// auth_chain.rs's DuressConfig and trigger_duress_unlock for the full
/// design. Requires the current master password so it can refuse a
/// suffix the real password already ends with, accepting one anyway
/// would mean every normal login accidentally triggers the wipe. We
/// don't keep the plaintext password resident (only its derived key),
/// so this is the one place the frontend has to prompt for it again,
/// the person already proved they know it to get this far, this is a
/// re-entry for the check, not a new trust boundary.
#[tauri::command]
fn configure_duress_suffix(
    suffix: String,
    current_password: String,
    state: State<SharedState>,
) -> Result<(), String> {
    let mut st = state.lock().unwrap();

    let vault = st.vault()?;
    let check_key = TieredVault::derive_master_key(&current_password, &vault.master_salt)
        .map_err(|e| e.to_string())?;
    let current_key = *st.master_key()?;
    if *check_key != current_key {
        return Err("Current password is incorrect".to_string());
    }

    if suffix.is_empty() {
        st.vault_mut()?.duress_config = None;
        return st.save();
    }
    // With anywhere-in-the-input word matching, the duress word must not
    // be a word of the real password AT ALL, if it were, every normal
    // login would fire the duress sequence.
    if auth_chain::tokenize(&current_password)
        .iter()
        .any(|t| t == &suffix)
    {
        return Err("Your real password contains this word, every normal login \
 would trigger the duress sequence. Choose a different word."
            .to_string());
    }
    let config = auth_chain::DuressConfig::create(&suffix).map_err(|e| e.to_string())?;
    st.vault_mut()?.duress_config = Some(config);
    st.save()
}

/// Removes the duress suffix entirely. Requires the current master
/// password for the same reason [configure_duress_suffix] does, this
/// disables a dead-man's-switch protection, so it shouldn't be silently
/// reachable by anyone who merely has an already-unlocked session (e.g.
/// a stolen unlocked laptop) without proving they know the real password.
#[tauri::command]
fn clear_duress_suffix(current_password: String, state: State<SharedState>) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    let vault = st.vault()?;
    let check_key = TieredVault::derive_master_key(&current_password, &vault.master_salt)
        .map_err(|e| e.to_string())?;
    let current_key = *st.master_key()?;
    if *check_key != current_key {
        return Err("Current password is incorrect".to_string());
    }
    st.vault_mut()?.duress_config = None;
    st.save()
}

#[tauri::command]
fn duress_suffix_configured(state: State<SharedState>) -> Result<bool, String> {
    let st = state.lock().unwrap();
    Ok(st.vault()?.duress_config.is_some())
}

// ── Gesture reveal (hidden-vault mode) ─────────────────────────────────────
// Configuring the gesture requires the current master password (the wrap
// key has to be encrypted under it, and setting a dead-man's-switch
// input shouldn't be reachable from a merely-unlocked session), and it
// deliberately cannot BE the master password, CONTAIN the duress word
// (that would trigger the duress sequence instead of revealing), or be
// empty. Clearing requires the password too, same as clear_duress_suffix.

#[derive(Serialize)]
struct GestureStatus {
    configured: bool,
    /// "password" | "pattern" | "security_question", the input widget the
    /// unlock screen should show for the reveal gesture.
    kind: Option<String>,
}

/// Whether a reveal gesture is configured. Reads only the vault file's
/// clear header, so it works while locked, the unlock screen calls this
/// to know which gesture input to render in hidden mode.
#[tauri::command]
fn gesture_status(state: State<SharedState>) -> GestureStatus {
    let st = state.lock().unwrap();
    let configured = st
        .vault
        .as_ref()
        .map(|v| v.gesture_config.is_some())
        .unwrap_or(false)
        || vault_file::read_gesture_config(&st.vault_path).is_some();
    let kind = vault_file::read_gesture_config(&st.vault_path).map(|g| g.kind.as_str().to_string());
    GestureStatus { configured, kind }
}

#[tauri::command]
fn configure_gesture(
    kind: String,
    gesture: String,
    current_password: String,
    state: State<SharedState>,
) -> Result<(), String> {
    let gesture_kind = match kind.as_str() {
        "password" => auth_chain::StepKind::Password,
        "pattern" => auth_chain::StepKind::Pattern,
        "security_question" => auth_chain::StepKind::SecurityQuestion,
        other => return Err(format!("Unsupported gesture kind: {}", other)),
    };

    let mut st = state.lock().unwrap();

    let vault = st.vault()?;
    let check_key = TieredVault::derive_master_key(&current_password, &vault.master_salt)
        .map_err(|e| e.to_string())?;
    let current_key = *st.master_key()?;
    if *check_key != current_key {
        return Err("Current password is incorrect".to_string());
    }

    // The gesture must not collide with the inputs the unlock flow already
    // gives other meanings to.
    if gesture == current_password {
        return Err("The gesture cannot be your master password, it would open the real vault instead of revealing it.".to_string());
    }
    if let Some(duress) = &vault.duress_config {
        if duress.match_word(&gesture).is_some() {
            return Err("The gesture cannot contain your duress word, that combination triggers the duress sequence instead of revealing the vault.".to_string());
        }
    }

    let config = auth_chain::GestureConfig::create(gesture_kind, &gesture, &current_key)
        .map_err(|e| e.to_string())?;
    st.vault_mut()?.gesture_config = Some(config);
    st.save()
}

#[tauri::command]
fn clear_gesture(current_password: String, state: State<SharedState>) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    let vault = st.vault()?;
    let check_key = TieredVault::derive_master_key(&current_password, &vault.master_salt)
        .map_err(|e| e.to_string())?;
    let current_key = *st.master_key()?;
    if *check_key != current_key {
        return Err("Current password is incorrect".to_string());
    }
    st.vault_mut()?.gesture_config = None;
    st.save()
}

#[derive(Serialize)]
struct EmergencyStatus {
    configured: bool,
    threshold: Option<u8>,
    total: Option<u8>,
}

/// Check whether emergency access is configured. Works even while the vault
/// is LOCKED, reads only the plaintext-adjacent header of the file, never
/// the encrypted body, so it reveals nothing beyond share counts.
#[tauri::command]
fn emergency_access_status(state: State<SharedState>) -> EmergencyStatus {
    let st = state.lock().unwrap();
    match vault_file::read_emergency_metadata(&st.vault_path) {
        Some((threshold, total)) => EmergencyStatus {
            configured: true,
            threshold: Some(threshold),
            total: Some(total),
        },
        None => EmergencyStatus {
            configured: false,
            threshold: None,
            total: None,
        },
    }
}

/// Recover a vault using emergency shares, without knowing the master
/// password. On success, the vault is immediately fully unlocked with a
/// NEW master password (set by the caller) and the auth chain is reset to
/// just that password, any pattern/security-question steps the user can
/// no longer prove are dropped, and the emergency blob itself is consumed
/// (the user must run setup_emergency_access again if they want it back).
#[tauri::command]
fn recover_vault_with_shares(
    shares: Vec<String>,
    new_password: String,
    state: State<SharedState>,
) -> Result<(), String> {
    validate_new_password(&new_password).map_err(|e| e.to_string())?;

    let mut st = state.lock().unwrap();
    if !st.license.licensed {
        return Err("LICENSE_REQUIRED".to_string());
    }
    let raw = fs::read(&st.vault_path).map_err(|e| format!("Cannot read vault file: {}", e))?;

    let (emergency_blob, body) = match vault_file::parse(&raw) {
        vault_file::ParseOutcome::V4(p) => (p.emergency_blob, p.body),
        vault_file::ParseOutcome::V3 {
            emergency_blob,
            body,
            ..
        } => (emergency_blob, body),
        vault_file::ParseOutcome::LegacyV2 {
            emergency_blob,
            body,
            ..
        } => (emergency_blob, body),
        _ => (None, Vec::new()),
    };
    let emergency_blob =
        emergency_blob.ok_or("No emergency access is configured for this vault.")?;

    let encoded_shares: Vec<crypto::sharding::EncodedShard> = shares
        .into_iter()
        .map(crypto::sharding::EncodedShard)
        .collect();

    let old_master_key = emergency_blob
        .verify_and_recover(&encoded_shares)
        .map_err(|_| {
            "Recovery failed, check that you entered enough correct shares.".to_string()
        })?;

    let mut vault = TieredVault::decrypt_and_deserialize(&body, &*old_master_key)
        .map_err(|_| "Recovery failed, the vault data could not be decrypted.".to_string())?;

    let result = vault
        .rekey(&*old_master_key, &new_password, true)
        .map_err(|e| e.to_string())?;
    // rekey() already replaced step 0 and cleared emergency_blob; explicitly
    // drop any extra factors too, since the user may not be able to prove
    // them anymore (that's the whole reason they needed emergency recovery).
    vault.auth_chain =
        auth_chain::AuthChain::single_password(&new_password).map_err(|e| e.to_string())?;

    let chain_len = vault.auth_chain.len().max(1);
    st.vault = Some(vault);
    st.master_key = Some(result.new_master_key);
    st.pending_step = chain_len;
    st.register_success();
    st.auto_lock.record_activity();
    st.save()
}

// ── Passkey / biometric unlock: REMOVED ─────────────────────────────────────────
//
// Every command that configured or performed a passkey/WebAuthn/OS-keyring
// unlock (passkey_status, setup_passkey_webauthn, setup_passkey_os_keyring,
// remove_passkey, unlock_with_webauthn_prf, unlock_with_os_keyring) lived
// here and has been removed, per an explicit instruction from the very
// start of this project: password-only unlock, no biometric/passkey
// alternative, because it's safer. This mirrors a deeper bug found and
// fixed the same pass on the Flutter side, where a DIFFERENT (simpler,
// magic-string) biometric mechanism turned out to be a real auth-chain
// bypass -- this Rust WebAuthn/PRF system was NOT that bug (it's a real,
// carefully-built cryptographic design, see passkey.rs), but the person's
// standing instruction covers it too, and removing the reachable surface
// is what actually matters for that instruction to mean anything.
//
// Deliberately NOT removed, and why: `PasskeyConfig`/`passkey_config` as
// types (passkey.rs, vault/tiered.rs) and as a section of the on-disk
// vault file format (vault_file.rs's binary layout, with its own
// length-prefixed byte range) are left in place. Hand-editing that binary
// offset math with no Rust compiler available in this environment to
// catch a mistake (confirmed unavailable, see item #7/#13 in TODO.md)
// is a real risk of corrupting vault file parsing for a change that
// doesn't need it: with every command above gone, nothing can ever WRITE
// a populated passkey_config again, so the field is permanently empty for
// any vault created from here on regardless of whether the format slot
// still technically exists. Reachable surface is what determines whether
// this instruction is actually satisfied, and it now is.

/// Shared tail of every unlock path: populate AppState, kick off the
/// auth-chain progress tracking, and report whether additional steps
/// remain. (Used to also serve PRF/keyring passkey unlock -- see the
/// removed-code comment just above for why those are gone.)
fn finish_unlock(
    st: &mut AppState,
    vault: TieredVault,
    master_key: Zeroizing<[u8; 32]>,
) -> Result<UnlockProgress, String> {
    st.hidden_session = false;
    let chain_len = vault.auth_chain.len().max(1);
    let next_info = if chain_len > 1 {
        vault.auth_chain.step_info().get(1).cloned()
    } else {
        None
    };

    st.vault = Some(vault);
    st.master_key = Some(master_key);
    st.pending_step = 1; // biometric/passkey satisfies the equivalent of "step 0"
    st.auto_lock.record_activity();
    st.register_success();

    Ok(UnlockProgress {
        fully_unlocked: chain_len <= 1,
        next_step: next_info,
        hidden: false,
        wiped: false,
    })
}

/// What a WRONG master password does. With a reveal gesture configured,
/// there is NO error and no failed-unlock look: the vault simply hides,
/// the session swaps to a fresh, fully-locked, empty decoy vault
/// ("fresh_vault_x") and hidden_session is set. The real vault file is
/// NOT touched, no deletion, no modification, not even a timestamp
/// change. Only the secret gesture (or the real password) brings the real
/// vault back; see trigger_wrong_password_hidden.
///
/// WITHOUT a gesture configured there is no hidden mode to fall back to,
/// so a wrong password behaves plainly: error message, failed attempt
/// counted (the register_failure backoff already ran).
fn wrong_password_outcome(st: &mut AppState) -> Result<UnlockProgress, String> {
    if vault_file::read_gesture_config(&st.vault_path).is_some() {
        trigger_wrong_password_hidden(st)
    } else {
        Err("Wrong password, or vault file is corrupted.".to_string())
    }
}

/// Executes the duress response: run the user-defined chaos sequence,
/// the exact steps picked at vault creation, in order. Swaps PHYSICALLY
/// exchange two tiers' storage positions, wipes REALLY destroy that tier
/// only (3-pass overwrite of every password blob), unlock steps bookend
/// the sequence. Then the vault opens normally, no error, nothing on
/// screen that could look suspicious to anyone watching. The wiped tiers
/// are simply gone; the rest of the vault behaves exactly as before.
///
/// [remaining] is the unlock input with the duress word removed, it must
/// be the REAL master password, because the wipes need the actual key to
/// be irreversible. Anything else (word + garbage) has nothing real to
/// wipe, so the whole input falls into hidden mode instead, which from
/// the outside looks identical to having typed just a wrong password.
fn trigger_duress_sequence(st: &mut AppState, remaining: String) -> Result<UnlockProgress, String> {
    let raw = fs::read(&st.vault_path).map_err(|_| "Auth failed".to_string())?;

    let (master_salt, body) = match vault_file::parse(&raw) {
        vault_file::ParseOutcome::V4(p) => (p.master_salt, p.body),
        vault_file::ParseOutcome::V3 {
            master_salt, body, ..
        } => (master_salt, body),
        vault_file::ParseOutcome::LegacyV2 {
            master_salt, body, ..
        } => (master_salt, body),
        vault_file::ParseOutcome::LegacyV1 { master_salt, body } => (master_salt, body),
        _ => return Err("Auth failed".to_string()),
    };

    let master_key = match TieredVault::derive_master_key(&remaining, &master_salt) {
        Ok(k) => k,
        Err(_) => {
            st.register_failure();
            return trigger_wrong_password_hidden(st);
        }
    };
    let mut vault = match TieredVault::decrypt_and_deserialize(&body, &*master_key) {
        Ok(v) => v,
        Err(_) => {
            st.register_failure();
            return trigger_wrong_password_hidden(st);
        }
    };

    // The duress word is removed from the stored config from here on: this
    // coercion is over, and the residue must not fire again for whoever
    // types the word next (there is no "reload the sequence" path once the
    // tiers have been swapped/wiped).
    vault.duress_config = None;
    // The decoy shadow is keyed to the (now-removed) duress config, a
    // stale one left behind would just be unopenable residue.
    let _ = decoy_sync::remove_decoy_store(&st.vault_path);

    // Run the sequence, in the exact order the user defined at creation.
    vault.execute_sequence();
    vault.chaos.reset();

    // Fully unlocked under the same master key, the person proved it by
    // typing the real password around the word.
    let chain_len = vault.auth_chain.len().max(1);
    st.vault = Some(vault);
    st.master_key = Some(master_key);
    st.pending_step = chain_len;
    st.pin_verified_tiers.clear();
    st.failed_attempts = 0;
    st.hidden_session = false;
    st.auto_lock.record_activity();
    st.register_success();
    drain_pending_sync_applies(st);

    // Persist the wiped/swapped vault.
    st.save()?;

    // Deliberately an ordinary-looking, fully-unlocked response: nothing
    // about it may distinguish this unlock from a normal one.
    Ok(UnlockProgress {
        fully_unlocked: true,
        next_step: None,
        hidden: false,
        wiped: false,
    })
}

/// The gesture was just typed into the unlock field and matched the stored
/// verifier. Reconstruct the master key from the gesture itself (the clear
/// header carries the master key wrapped under a gesture-derived key, see
/// GestureConfig), decrypt the real vault from disk (untouched the whole
/// time hidden mode was active), and fully unlock it. One step, no
/// password needed, the gesture IS the second secret.
fn trigger_gesture_reveal(
    st: &mut AppState,
    gesture: &auth_chain::GestureConfig,
    typed: &str,
) -> Result<UnlockProgress, String> {
    // matches() already succeeded on the verifier; this reconstructs the
    // actual key material from the same gesture input.
    let master_key = gesture
        .reveal_master_key(typed)
        .map_err(|_| "Auth failed".to_string())?;

    let raw = fs::read(&st.vault_path).map_err(|_| "Auth failed".to_string())?;

    let body = match vault_file::parse(&raw) {
        vault_file::ParseOutcome::V4(p) => p.body,
        vault_file::ParseOutcome::V3 { body, .. } => body,
        vault_file::ParseOutcome::LegacyV2 { body, .. } => body,
        vault_file::ParseOutcome::LegacyV1 { body, .. } => body,
        _ => return Err("Auth failed".to_string()),
    };

    let vault = TieredVault::decrypt_and_deserialize(&body, &*master_key)
        .map_err(|_| "Auth failed".to_string())?;

    // The gesture holder just proved the second secret: unlock fully and
    // end any hidden-mode session.
    let chain_len = vault.auth_chain.len().max(1);
    st.vault = Some(vault);
    st.master_key = Some(master_key);
    st.pending_step = chain_len;
    st.pin_verified_tiers.clear();
    st.failed_attempts = 0;
    st.hidden_session = false;
    st.auto_lock.record_activity();
    st.register_success();
    drain_pending_sync_applies(st);

    Ok(UnlockProgress {
        fully_unlocked: true,
        next_step: None,
        hidden: false,
        wiped: false,
    })
}

/// One-time transition into hidden mode after a wrong password: swap the
/// session to a fresh, fully-locked, empty vault and hide the real one.
/// Idempotent, a second wrong password while already hidden just
/// re-enters hidden mode with a fresh decoy (the real vault stays hidden
/// on disk the whole time; the decoy vault is never saved over it).
fn trigger_wrong_password_hidden(st: &mut AppState) -> Result<UnlockProgress, String> {
    // Hidden mode requires a configured reveal gesture, without one there
    // is no way back from an empty screen, so wrong passwords error instead.
    if vault_file::read_gesture_config(&st.vault_path).is_none() {
        return Err("Wrong password, or vault file is corrupted.".to_string());
    }
    // A genuinely-empty chaos sequence is fine now that ChaosEngine::new
    // is lenient, the decoy has no chaos feature to track.
    let (decoy, _) = TieredVault::new(
        &format!(
            "fresh_vault_{}",
            rand::Rng::gen::<u32>(&mut rand::thread_rng())
        ),
        Vec::new(),
    )
    .map_err(|e| e.to_string())?;

    st.vault = Some(decoy);
    st.master_key = None;
    st.pending_step = 0;
    st.pin_verified_tiers.clear();
    st.failed_attempts = 0;
    st.hidden_session = true;
    st.auto_lock.record_activity();

    Ok(UnlockProgress {
        fully_unlocked: false,
        next_step: None,
        hidden: true,
        wiped: false,
    })
}

// ── Backups ────────────────────────────────────────────────────────────────────

#[tauri::command]
fn get_backup_schedule(state: State<SharedState>) -> backup_scheduler::BackupScheduleConfig {
    state.lock().unwrap().config.backup_schedule.clone()
}

#[tauri::command]
fn set_backup_schedule(
    schedule: backup_scheduler::BackupScheduleConfig,
    state: State<SharedState>,
) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    st.config.backup_schedule = schedule;
    let cfg = st.config.clone();
    cfg.save(&st.config_path).map_err(|e| e.to_string())
}

/// Run a backup right now, regardless of schedule. Requires full unlock
/// (we need the vault's seed_b, which lives inside the encrypted body).
#[tauri::command]
fn run_backup_now(state: State<SharedState>) -> Result<String, String> {
    let mut st = state.lock().unwrap();
    let output_dir = {
        let dir = st.config.backup_schedule.output_dir.clone();
        if dir.is_empty() {
            return Err("Choose a backup folder first (Settings -> Backups).".to_string());
        }
        dir
    };

    let seed_b = st.vault()?.seed_b;
    let vault_bytes = fs::read(&st.vault_path).map_err(|e| e.to_string())?;

    let backup_sys = vault::BackupSystem::new(seed_b);
    let file = backup_sys
        .backup_whole_vault(&vault_bytes)
        .map_err(|e| e.to_string())?;
    let encoded = vault::BackupSystem::encode_backup(&file).map_err(|e| e.to_string())?;

    let path = backup_scheduler::write_backup_file(&output_dir, encoded.as_bytes())
        .map_err(|e| e.to_string())?;

    let max_keep = st.config.backup_schedule.max_backups;
    backup_scheduler::prune_old_backups(&output_dir, max_keep);

    st.config.backup_schedule.last_backup_at = chrono::Utc::now().timestamp();
    let cfg = st.config.clone();
    cfg.save(&st.config_path).map_err(|e| e.to_string())?;

    Ok(path.to_string_lossy().to_string())
}

/// Called on unlock (and optionally on a frontend timer) to silently run a
/// backup if the configured schedule says one is due. Returns the path if a
/// backup ran, or None if nothing was due / scheduling is disabled.
#[tauri::command]
fn check_and_run_scheduled_backup(state: State<SharedState>) -> Option<String> {
    let due = {
        let st = state.lock().unwrap();
        st.config.backup_schedule.is_due() && st.is_unlocked()
    };
    if !due {
        return None;
    }
    run_backup_now(state).ok()
}

#[tauri::command]
fn list_backup_files(output_dir: String) -> Vec<backup_scheduler::BackupFileInfo> {
    backup_scheduler::list_backup_files(&output_dir)
}

/// Restore the live vault file from a backup. This OVERWRITES vault.pvx with
/// the historical encrypted bytes, afterward the caller must unlock with
/// whatever master password / auth-chain was active at backup time. Works
/// without prior unlock (this IS the disaster-recovery path).
#[tauri::command]
fn restore_from_backup_file(
    path: String,
    seed_b_hex: String,
    app: AppHandle,
    state: State<SharedState>,
) -> Result<(), String> {
    let mut st = state.lock().unwrap();

    let encoded =
        fs::read_to_string(&path).map_err(|e| format!("Cannot read backup file: {}", e))?;
    let file = vault::BackupSystem::decode_backup(&encoded)
        .map_err(|_| "Invalid or corrupted backup file.".to_string())?;
    let backup_sys = vault::BackupSystem::from_seed_b_hex(&seed_b_hex)
        .map_err(|_| "Invalid Seed B.".to_string())?;
    let vault_bytes = backup_sys
        .restore_whole_vault(&file)
        .map_err(|_| "Wrong Seed B, or this backup file is corrupted.".to_string())?;

    fs::write(&st.vault_path, &*vault_bytes).map_err(|e| e.to_string())?;
    st.lock_now();
    drop(st);
    let _ = app.emit_all("vault-locked", ());
    Ok(())
}

// ── Access policy (parental controls / travel mode) ─────────────────────────────
// These commands require full unlock, managing the policy itself is not
// subject to the policy (you must already be authenticated to change what
// gates a tier). Reading/writing always also runs a cheap expiry sweep so
// the UI never shows a stale "travel mode active" badge past its expiry.

#[tauri::command]
fn get_access_policy(state: State<SharedState>) -> Result<access_policy::AccessPolicy, String> {
    let mut st = state.lock().unwrap();
    st.vault_mut()?.access_policy.expire_travel_mode_if_due();
    // A travel-mode expiry just swept above (or one that already expired
    // before this call) may free up a tier a pending item was waiting
    // on -- and this command is already what the frontend polls/calls on
    // navigation, so it's a natural, cheap place to also catch that,
    // ahead of periodic_pending_apply_drain's up-to-60s timer.
    drain_pending_sync_applies(&mut st);
    Ok(st.vault()?.access_policy.clone())
}

#[tauri::command]
fn set_tier_time_window(
    tier: Tier,
    window: Option<access_policy::TimeWindow>,
    state: State<SharedState>,
) -> Result<(), String> {
    if let Some(w) = &window {
        w.validate().map_err(|e| e.to_string())?;
    }
    let mut st = state.lock().unwrap();
    st.vault_mut()?.access_policy.tier_mut(tier).time_window = window;
    st.save()?;
    // The edit itself may have just made this tier's window open right
    // now (widened it, or removed it entirely) -- worth an immediate
    // retry rather than waiting for the next unrelated drain.
    drain_pending_sync_applies(&mut st);
    Ok(())
}

#[tauri::command]
fn set_tier_pin(tier: Tier, pin: Option<String>, state: State<SharedState>) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    let policy = st.vault_mut()?.access_policy.tier_mut(tier);
    match pin {
        Some(p) => policy.set_pin(&p).map_err(|e| e.to_string())?,
        None => policy.clear_pin(),
    }
    st.save()
}

/// Verify a tier's quick PIN. On success, the tier stays "PIN-verified" for
/// the rest of this unlock session (cleared on lock). This is intentionally
/// lighter-weight than the master auth chain, see access_policy.rs doc
/// comment for the threat model this protects against.
#[tauri::command]
fn verify_tier_pin(tier: Tier, pin: String, state: State<SharedState>) -> Result<bool, String> {
    let mut st = state.lock().unwrap();
    let ok = st.vault()?.access_policy.tier(tier).verify_pin(&pin);
    if ok {
        st.pin_verified_tiers.insert(tier);
        st.register_success();
        // This tier specifically may now be able to accept a sync
        // approval that was deferred while it was PIN-gated -- see
        // drain_pending_sync_applies's doc comment.
        drain_pending_sync_applies(&mut st);
    } else {
        st.register_failure();
    }
    Ok(ok)
}

#[tauri::command]
fn set_travel_mode(
    tiers: Vec<Tier>,
    duration_hours: Option<u32>,
    state: State<SharedState>,
) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    st.vault_mut()?
        .access_policy
        .enable_travel_mode(&tiers, duration_hours);
    st.save()
}

#[tauri::command]
fn clear_travel_mode(state: State<SharedState>) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    st.vault_mut()?.access_policy.disable_travel_mode();
    st.save()?;
    // Every tier that was travel-hidden may now be accessible -- retry
    // immediately rather than waiting for the next unrelated drain or
    // periodic_pending_apply_drain's up-to-60s timer.
    drain_pending_sync_applies(&mut st);
    Ok(())
}

/// Check current accessibility of a tier without attempting to actually
/// derive its key. Used by the frontend to decide what to show in the tier
/// switcher (greyed out / PIN prompt / "back at 8am" message) before the
/// user even tries to open it.
#[tauri::command]
fn tier_access_status(
    tier: Tier,
    state: State<SharedState>,
) -> Result<access_policy::TierAccessStatus, String> {
    let st = state.lock().unwrap();
    let vault = st.vault()?;
    let policy = vault.access_policy.tier(tier);

    if vault.access_policy.is_tier_currently_travel_hidden(tier) {
        return Ok(access_policy::TierAccessStatus {
            accessible: false,
            reason: Some(access_policy::AccessDenialReason::TravelModeHidden),
        });
    }
    if let Some(window) = &policy.time_window {
        if !window.is_open_now() {
            return Ok(access_policy::TierAccessStatus {
                accessible: false,
                reason: Some(access_policy::AccessDenialReason::OutsideTimeWindow {
                    start_minute: window.start_minute,
                    end_minute: window.end_minute,
                }),
            });
        }
    }
    if policy.has_pin() && !st.pin_verified_tiers.contains(&tier) {
        return Ok(access_policy::TierAccessStatus {
            accessible: false,
            reason: Some(access_policy::AccessDenialReason::PinRequired),
        });
    }
    Ok(access_policy::TierAccessStatus {
        accessible: true,
        reason: None,
    })
}

// ── Family Mode: multi-vault registry ────────────────────────────────────────────
// Each named vault below is a fully independent, separately-encrypted vault
// file, see vault_registry.rs for the security boundary this does (and does
// not) provide.

#[tauri::command]
fn list_vaults(state: State<SharedState>) -> Vec<vault_registry::VaultMeta> {
    let st = state.lock().unwrap();
    let data_dir = match st.vault_path.parent() {
        Some(d) => d.to_path_buf(),
        None => return vec![],
    };
    let mut registry = vault_registry::VaultRegistry::load(&data_dir);
    if registry.ensure_default_registered(&data_dir) {
        let _ = registry.save(&data_dir);
    }
    registry.vaults
}

#[tauri::command]
fn current_vault_meta(state: State<SharedState>) -> Option<vault_registry::VaultMeta> {
    let st = state.lock().unwrap();
    let data_dir = st.vault_path.parent()?.to_path_buf();
    let filename = st.vault_path.file_name()?.to_string_lossy().to_string();
    let mut registry = vault_registry::VaultRegistry::load(&data_dir);
    registry.ensure_default_registered(&data_dir);
    registry.vaults.into_iter().find(|v| v.filename == filename)
}

/// Register a new named vault slot and point the app at it. Does NOT create
/// the actual vault file, call create_vault() next (it writes to whatever
/// vault_path is currently selected, which this command just changed).
#[tauri::command]
fn create_named_vault(
    name: String,
    color: String,
    is_admin: bool,
    state: State<SharedState>,
) -> Result<vault_registry::VaultMeta, String> {
    if name.trim().is_empty() {
        return Err("Name cannot be empty".to_string());
    }
    let mut st = state.lock().unwrap();
    st.lock_now(); // never leave a previous vault's secrets in memory mid-switch
    let data_dir = st
        .vault_path
        .parent()
        .ok_or("No data directory")?
        .to_path_buf();
    let mut registry = vault_registry::VaultRegistry::load(&data_dir);
    registry.ensure_default_registered(&data_dir);
    let meta = registry.add(name, color, is_admin);
    registry.save(&data_dir).map_err(|e| e.to_string())?;
    st.vault_path = data_dir.join(&meta.filename);
    Ok(meta)
}

/// Switch the app to an existing named vault (locks whatever's currently
/// open first). The frontend should follow this with unlock_vault() using
/// that vault's own password.
#[tauri::command]
fn switch_vault(filename: String, state: State<SharedState>) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    st.lock_now();
    let data_dir = st
        .vault_path
        .parent()
        .ok_or("No data directory")?
        .to_path_buf();
    st.vault_path = data_dir.join(&filename);
    Ok(())
}

#[tauri::command]
fn rename_vault(
    filename: String,
    new_name: String,
    state: State<SharedState>,
) -> Result<(), String> {
    if new_name.trim().is_empty() {
        return Err("Name cannot be empty".to_string());
    }
    let st = state.lock().unwrap();
    let data_dir = st
        .vault_path
        .parent()
        .ok_or("No data directory")?
        .to_path_buf();
    let mut registry = vault_registry::VaultRegistry::load(&data_dir);
    registry.rename(&filename, new_name);
    registry.save(&data_dir).map_err(|e| e.to_string())
}

/// Remove a vault from the picker AND delete its file. Refuses to delete the
/// vault that's currently open and unlocked, the caller must switch away or
/// lock first. This is local file deletion with no extra password check
/// (consistent with the existing single-vault threat model: anyone with
/// filesystem access could already delete vault.pvx manually).
#[tauri::command]
fn delete_vault(filename: String, state: State<SharedState>) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    let data_dir = st
        .vault_path
        .parent()
        .ok_or("No data directory")?
        .to_path_buf();
    let target = data_dir.join(&filename);

    if st.vault_path == target && st.is_unlocked() {
        return Err("Lock or switch away from this vault before deleting it.".to_string());
    }

    // Delete the actual file BEFORE touching the registry, and check the
    // result. A vault slot can exist in the registry with no file yet (if
    // create_named_vault was called but create_vault never followed up),
    // so a missing file is fine -- but any OTHER failure (permissions, file
    // in use, etc.) must stop here and leave the registry untouched. The
    // previous version removed the registry entry unconditionally and threw
    // away the deletion result, so a failed delete would silently leave the
    // encrypted file orphaned on disk while the picker reported success and
    // made the vault disappear from the list.
    match fs::remove_file(&target) {
        Ok(()) => {}
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
        Err(e) => return Err(format!("Could not delete vault file: {e}")),
    }

    let mut registry = vault_registry::VaultRegistry::load(&data_dir);
    registry.remove(&filename);
    registry.save(&data_dir).map_err(|e| e.to_string())?;

    // If we just deleted the currently-selected (but locked) vault, fall
    // back to the default so the app doesn't point at a missing file.
    if st.vault_path == target {
        st.vault_path = data_dir.join("vault.pvx");
    }
    Ok(())
}

// ── Entry commands ─────────────────────────────────────────────────────────────

#[tauri::command]
fn list_entries(
    tier: Tier,
    app: AppHandle,
    state: State<SharedState>,
) -> Result<Vec<EntrySummary>, String> {
    let mut st = state.lock().unwrap();
    auto_lock_gate(&mut st, &app)?;
    st.auto_lock.record_activity();
    st.assert_tier_accessible(tier)?;
    let vault = st.vault()?;
    Ok(vault.entries_in_tier(tier))
}

#[derive(Serialize)]
struct CustomFieldView {
    id: String,
    label: String,
    kind: CustomFieldType,
    value: String,
}

/// Return an entry's custom fields with values decrypted for display and
/// editing. Hidden fields are included on purpose: the editor round-trips
/// these objects back through update_entry, which replaces the whole list, so
/// omitting the real value here would silently overwrite it with the masked
/// text the UI shows.
#[tauri::command]
fn get_custom_fields(
    entry_id: String,
    app: AppHandle,
    state: State<SharedState>,
) -> Result<Vec<CustomFieldView>, String> {
    let mut st = state.lock().unwrap();
    auto_lock_gate(&mut st, &app)?;
    st.auto_lock.record_activity();

    let (tier, fields) = {
        let entry = st.vault()?.get_entry(&entry_id).ok_or("Entry not found")?;
        (entry.tier, entry.custom_fields.clone())
    };
    let crypto = VaultCrypto::new(st.tier_key(tier)?);

    fields
        .into_iter()
        .map(|f| {
            let CustomField {
                id,
                label,
                kind,
                value,
            } = f;
            let value = match kind {
                CustomFieldType::Hidden => {
                    let blob: EncryptedBlob =
                        serde_json::from_value(value).map_err(|e| e.to_string())?;
                    crypto
                        .decrypt_str(&blob)
                        .map_err(|e| e.to_string())?
                        .to_string()
                }
                CustomFieldType::Boolean => value.as_bool().unwrap_or(false).to_string(),
                CustomFieldType::Text => value.as_str().unwrap_or("").to_string(),
            };
            Ok(CustomFieldView {
                id,
                label,
                kind,
                value,
            })
        })
        .collect()
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct CustomFieldInput {
    label: String,
    kind: CustomFieldType,
    value: String,
}

#[derive(Deserialize)]
struct NewEntryRequest {
    tier: Tier,
    #[serde(default)]
    entry_kind: EntryKind,
    title: String,
    username: String,
    password: String,
    url: String,
    icon_url: Option<String>,
    folder_id: Option<String>,
    notes: Option<String>,
    tags: Vec<String>,
    favorite: Option<bool>,
    expiry_days: Option<u32>,
    custom_fields: Option<Vec<CustomFieldInput>>,
    totp_input: Option<String>,
    totp_pin: Option<String>,
    totp_kind: Option<TotpKind>,
}

#[tauri::command]
fn add_entry(req: NewEntryRequest, state: State<SharedState>) -> Result<String, String> {
    let mut st = state.lock().unwrap();
    let tier_key = st.tier_key(req.tier)?;
    let crypto = VaultCrypto::new(tier_key);
    let encrypted_pw = crypto
        .encrypt_str(&req.password)
        .map_err(|e| e.to_string())?;

    let mut entry =
        crate::vault::Entry::new(req.tier, req.title, req.username, encrypted_pw, req.url);
    entry.entry_kind = req.entry_kind;
    entry.notes = req.notes;
    entry.icon_url = req.icon_url;
    entry.folder_id = req.folder_id;
    entry.tags = req.tags;
    entry.favorite = req.favorite.unwrap_or(false);
    entry.expiry_days = req.expiry_days;

    if let Some(fields) = req.custom_fields {
        for f in fields {
            let value_json = match f.kind {
                CustomFieldType::Hidden => {
                    let blob = crypto.encrypt_str(&f.value).map_err(|e| e.to_string())?;
                    serde_json::to_value(blob).map_err(|e| e.to_string())?
                }
                CustomFieldType::Boolean => serde_json::Value::Bool(f.value == "true"),
                CustomFieldType::Text => serde_json::Value::String(f.value),
            };
            entry.custom_fields.push(CustomField {
                id: uuid::Uuid::new_v4().to_string(),
                label: f.label,
                kind: f.kind,
                value: value_json,
            });
        }
    }

    if let Some(totp_input) = req.totp_input {
        let (secret_b32, kind, digits, period, algo, pin_required) =
            resolve_totp_input(&totp_input, req.totp_pin.as_deref()).map_err(|e| e.to_string())?;

        let (kind, digits, period, algo, pin_required) = if let Some(override_kind) = req.totp_kind
        {
            totp_params_for_kind(override_kind)
        } else {
            (kind, digits, period, algo, pin_required)
        };

        let mut payload = secret_b32;
        if let Some(pin) = &req.totp_pin {
            payload = format!("{}\u{0}{}", payload, pin);
        }

        let blob = crypto.encrypt_str(&payload).map_err(|e| e.to_string())?;
        entry.totp_secret = Some(blob);
        entry.totp_config = Some(TotpConfigData {
            kind,
            digits,
            period,
            algorithm: algo,
            pin_required,
        });
    }

    let id = entry.id.clone();
    st.vault_mut()?.add_entry(entry);
    st.save()?;
    Ok(id)
}

fn resolve_totp_input(
    input: &str,
    pin: Option<&str>,
) -> Result<(String, TotpKind, u32, u64, String, bool)> {
    let input = input.trim();

    if input.starts_with("otpauth://") {
        let cfg = parse_otpauth_uri(input, pin)?;
        let secret_b32 = base32::encode(base32::Alphabet::RFC4648 { padding: false }, &cfg.secret);
        let kind = match cfg.otp_type {
            OtpType::Totp => TotpKind::Totp,
            OtpType::Steam => TotpKind::Steam,
            OtpType::Yandex => TotpKind::Yandex,
            OtpType::Motp => TotpKind::Motp,
        };
        let algo = match cfg.algorithm {
            TotpAlgorithm::Sha1 => "SHA1",
            TotpAlgorithm::Sha256 => "SHA256",
            TotpAlgorithm::Sha512 => "SHA512",
        }
        .to_string();
        let pin_required = matches!(kind, TotpKind::Yandex | TotpKind::Motp);
        return Ok((secret_b32, kind, cfg.digits, cfg.period, algo, pin_required));
    }

    TotpConfig::default_google(input)?;
    Ok((
        input.to_uppercase(),
        TotpKind::Totp,
        6,
        30,
        "SHA1".to_string(),
        false,
    ))
}

/// Return the default TOTP parameters for a given kind (used when the user
/// explicitly picks a kind from the UI, rather than inferring it from an
/// otpauth:// URI).
fn totp_params_for_kind(kind: TotpKind) -> (TotpKind, u32, u64, String, bool) {
    match kind {
        TotpKind::Totp => (TotpKind::Totp, 6, 30, "SHA1".into(), false),
        TotpKind::Steam => (TotpKind::Steam, 5, 30, "SHA1".into(), false),
        TotpKind::Yandex => (TotpKind::Yandex, 8, 30, "SHA256".into(), true),
        TotpKind::Motp => (TotpKind::Motp, 6, 10, "SHA1".into(), true),
    }
}

#[tauri::command]
fn get_password(
    entry_id: String,
    app: AppHandle,
    state: State<SharedState>,
) -> Result<String, String> {
    let mut st = state.lock().unwrap();
    auto_lock_gate(&mut st, &app)?;
    st.auto_lock.record_activity();

    let entry_tier = st
        .vault()?
        .get_entry(&entry_id)
        .ok_or("Entry not found")?
        .tier;
    let tier_key = st.tier_key(entry_tier)?;
    let vault = st.vault()?;
    let entry = vault.get_entry(&entry_id).ok_or("Entry not found")?;
    let crypto = VaultCrypto::new(tier_key);
    let pw = crypto
        .decrypt_str(&entry.password)
        .map_err(|e| e.to_string())?;
    Ok(pw.to_string())
}

#[tauri::command]
fn copy_password(
    entry_id: String,
    app: AppHandle,
    state: State<SharedState>,
) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    auto_lock_gate(&mut st, &app)?;
    let entry_tier = st
        .vault()?
        .get_entry(&entry_id)
        .ok_or("Entry not found")?
        .tier;
    let tier_key = st.tier_key(entry_tier)?;
    let pw = {
        let vault = st.vault()?;
        let entry = vault.get_entry(&entry_id).ok_or("Entry not found")?;
        let crypto = VaultCrypto::new(tier_key);
        crypto
            .decrypt_str(&entry.password)
            .map_err(|e| e.to_string())?
            .to_string()
    };
    st.clipboard
        .copy_and_schedule_clear(&pw)
        .map_err(|e| e.to_string())?;
    st.auto_lock.record_activity();
    Ok(())
}

#[tauri::command]
fn copy_username(entry_id: String, state: State<SharedState>) -> Result<(), String> {
    let st = state.lock().unwrap();
    let username = {
        let vault = st.vault()?;
        let entry = vault.get_entry(&entry_id).ok_or("Entry not found")?;
        entry.username.clone()
    };
    st.clipboard
        .copy_and_schedule_clear(&username)
        .map_err(|e| e.to_string())?;
    Ok(())
}

/// Copies arbitrary text the UI already holds (generated passwords, recovery
/// phrases, share links) through the same auto-clear policy as entry secrets,
/// so every copy path honours the user's configured delay.
#[tauri::command]
fn copy_text(text: String, state: State<SharedState>) -> Result<(), String> {
    let st = state.lock().unwrap();
    st.clipboard
        .copy_and_schedule_clear(&text)
        .map_err(|e| e.to_string())
}

/// Soft-delete: moves an entry to the Trash. The entry stays encrypted in
/// the vault file and can be restored via `restore_from_trash`. Use
/// `delete_forever` for permanent, irrecoverable deletion.
#[tauri::command]
fn delete_entry(
    entry_id: String,
    app: AppHandle,
    state: State<SharedState>,
) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    auto_lock_gate(&mut st, &app)?;
    st.vault_mut()?
        .delete_entry(&entry_id)
        .map_err(|e| e.to_string())?;
    st.save()?;
    st.auto_lock.record_activity();
    Ok(())
}

// ── Trash / recycle bin ────────────────────────────────────────────────────────

/// List all entries currently in the Trash (soft-deleted), across all tiers,
/// newest-deleted first.
#[tauri::command]
fn list_trash(app: AppHandle, state: State<SharedState>) -> Result<Vec<TrashSummary>, String> {
    let mut st = state.lock().unwrap();
    auto_lock_gate(&mut st, &app)?;
    st.auto_lock.record_activity();
    Ok(st.vault()?.trash_entries())
}

/// Restore a trashed entry back to its original tier (clears deleted_at).
#[tauri::command]
fn restore_from_trash(
    entry_id: String,
    app: AppHandle,
    state: State<SharedState>,
) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    auto_lock_gate(&mut st, &app)?;
    st.vault_mut()?
        .restore_entry(&entry_id)
        .map_err(|e| e.to_string())?;
    st.save()?;
    st.auto_lock.record_activity();
    Ok(())
}

/// Permanently and irrecoverably delete a single entry that is already in the
/// Trash. Encrypted password bytes are three-pass wiped before removal.
/// Returns an error if the entry is not in the Trash (two-step contract).
#[tauri::command]
fn delete_forever(
    entry_id: String,
    app: AppHandle,
    state: State<SharedState>,
) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    auto_lock_gate(&mut st, &app)?;
    st.vault_mut()?
        .delete_entry_forever(&entry_id)
        .map_err(|e| e.to_string())?;
    st.save()?;
    st.auto_lock.record_activity();
    Ok(())
}

/// Permanently erase every entry currently in the Trash. Returns the count
/// of entries permanently deleted.
#[tauri::command]
fn empty_trash(app: AppHandle, state: State<SharedState>) -> Result<usize, String> {
    let mut st = state.lock().unwrap();
    auto_lock_gate(&mut st, &app)?;
    let count = st.vault_mut()?.empty_trash();
    st.save()?;
    st.auto_lock.record_activity();
    Ok(count)
}

/// Count of entries currently in the Trash (for the sidebar badge).
/// Returns 0 if the vault is locked, never errors.
#[tauri::command]
fn trash_count(state: State<SharedState>) -> usize {
    let st = state.lock().unwrap();
    if !st.is_unlocked() {
        return 0;
    }
    st.vault().map(|v| v.trash_entries().len()).unwrap_or(0)
}

#[tauri::command]
fn toggle_favorite(entry_id: String, state: State<SharedState>) -> Result<bool, String> {
    let mut st = state.lock().unwrap();
    let new_val = {
        let vault = st.vault_mut()?;
        let entry = vault.get_entry_mut(&entry_id).ok_or("Entry not found")?;
        entry.favorite = !entry.favorite;
        let new_val = entry.favorite;
        entry.record_history(
            "favorite",
            HistoryValue::Plain((!new_val).to_string()),
            HistoryValue::Plain(new_val.to_string()),
        );
        entry.touch();
        new_val
    };
    st.save()?;
    Ok(new_val)
}

#[tauri::command]
fn toggle_pinned(entry_id: String, state: State<SharedState>) -> Result<bool, String> {
    let mut st = state.lock().unwrap();
    let new_val = {
        let vault = st.vault_mut()?;
        let entry = vault.get_entry_mut(&entry_id).ok_or("Entry not found")?;
        entry.pinned = !entry.pinned;
        let new_val = entry.pinned;
        entry.record_history(
            "pinned",
            HistoryValue::Plain((!new_val).to_string()),
            HistoryValue::Plain(new_val.to_string()),
        );
        entry.touch();
        new_val
    };
    st.save()?;
    Ok(new_val)
}

#[tauri::command]
fn set_password(
    entry_id: String,
    new_password: String,
    state: State<SharedState>,
) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    let entry_tier = st
        .vault()?
        .get_entry(&entry_id)
        .ok_or("Entry not found")?
        .tier;
    let tier_key = st.tier_key(entry_tier)?;
    let crypto = VaultCrypto::new(tier_key);
    let blob = crypto
        .encrypt_str(&new_password)
        .map_err(|e| e.to_string())?;

    {
        let vault = st.vault_mut()?;
        let entry = vault.get_entry_mut(&entry_id).ok_or("Entry not found")?;
        entry.password = blob;
        entry.mark_password_changed();
        // Record that the password changed, we never store the old/new value, just the event.
        entry.record_history("password", HistoryValue::Redacted, HistoryValue::Redacted);
    }
    st.save()
}

// ── move_entry_tier: drag-and-drop entry between tiers ──────────────────────────

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct MoveEntryTierRequest {
    entry_id: String,
    new_tier: Tier,
}

#[tauri::command]
fn move_entry_tier(req: MoveEntryTierRequest, state: State<SharedState>) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    // Get the entry's current tier and the entry itself before moving
    let old_tier = {
        let vault = st.vault()?;
        let entry = vault.get_entry(&req.entry_id).ok_or("Entry not found")?;
        entry.tier
    };
    // Don't move if already in the target tier
    if old_tier == req.new_tier {
        return Ok(());
    }
    // Decrypt with old tier key, re-encrypt with new tier key
    let old_tier_key = st.tier_key(old_tier)?;
    let new_tier_key = st.tier_key(req.new_tier)?;
    let old_crypto = VaultCrypto::new(old_tier_key);
    let new_crypto = VaultCrypto::new(new_tier_key);
    {
        let vault = st.vault_mut()?;
        let entry = vault
            .get_entry_mut(&req.entry_id)
            .ok_or("Entry not found")?;
        // Re-encrypt password with new tier key
        let pw_plain = old_crypto
            .decrypt_str(&entry.password)
            .map_err(|e| e.to_string())?;
        entry.password = new_crypto
            .encrypt_str(&pw_plain)
            .map_err(|e| e.to_string())?;
        // Re-encrypt TOTP secret if present
        if let Some(ref totp_blob) = entry.totp_secret {
            let totp_plain = old_crypto
                .decrypt_str(totp_blob)
                .map_err(|e| e.to_string())?;
            entry.totp_secret = Some(
                new_crypto
                    .encrypt_str(&totp_plain)
                    .map_err(|e| e.to_string())?,
            );
        }
        // Hidden custom fields are encrypted under the tier key too.
        for field in &mut entry.custom_fields {
            if field.kind == CustomFieldType::Hidden {
                let blob: EncryptedBlob =
                    serde_json::from_value(field.value.clone()).map_err(|e| e.to_string())?;
                let plain = old_crypto.decrypt_str(&blob).map_err(|e| e.to_string())?;
                field.value = serde_json::to_value(
                    new_crypto.encrypt_str(&plain).map_err(|e| e.to_string())?,
                )
                .map_err(|e| e.to_string())?;
            }
        }
        // Attachments are encrypted under the tier key too.
        for attachment in &mut entry.attachments {
            let raw = old_crypto
                .decrypt_bytes(&attachment.data)
                .map_err(|e| e.to_string())?;
            attachment.data = new_crypto
                .encrypt_bytes(&raw)
                .map_err(|e| e.to_string())?;
        }
    }
    // Now move the entry to the new tier
    {
        let vault = st.vault_mut()?;
        vault
            .move_entry_to_tier(&req.entry_id, req.new_tier)
            .map_err(|e| e.to_string())?;
    }
    st.save()
}

// ── update_entry: edit non-secret metadata ─────────────────────────────────────
//
// Passwords are never updated here, use set_password for that (it re-encrypts
// with a fresh nonce). This command handles all other mutable fields: title,
// username, URL, icon, notes, tags, expiry, favorite. This keeps the mutation
// surface small and the re-encryption path unambiguous.

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct UpdateEntryRequest {
    entry_id: String,
    title: Option<String>,
    username: Option<String>,
    url: Option<String>,
    icon_url: Option<String>,
    clear_icon: Option<bool>,
    folder_id: Option<String>,
    clear_folder: Option<bool>,
    notes: Option<String>,
    clear_notes: Option<bool>,
    tags: Option<Vec<String>>,
    favorite: Option<bool>,
    expiry_days: Option<u32>,
    custom_fields: Option<Vec<CustomFieldInput>>,
    totp_input: Option<String>,
    totp_pin: Option<String>,
    totp_kind: Option<TotpKind>,
    clear_totp: Option<bool>,
}

#[tauri::command]
fn update_entry(req: UpdateEntryRequest, state: State<SharedState>) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    // Get tier key upfront (before mutable borrow) if custom_fields or totp need it
    let tier_key_opt = if req.custom_fields.is_some() || req.totp_input.is_some() {
        let vault = st.vault()?;
        let entry = vault.get_entry(&req.entry_id).ok_or("Entry not found")?;
        Some(st.tier_key(entry.tier)?)
    } else {
        None
    };
    {
        let vault = st.vault_mut()?;
        let entry = vault
            .get_entry_mut(&req.entry_id)
            .ok_or("Entry not found")?;

        if let Some(title) = req.title {
            if title != entry.title {
                let old = HistoryValue::Plain(entry.title.clone());
                entry.title = title.clone();
                entry.record_history("title", old, HistoryValue::Plain(title));
            }
        }
        if let Some(username) = req.username {
            if username != entry.username {
                let old = HistoryValue::Plain(entry.username.clone());
                entry.username = username.clone();
                entry.record_history("username", old, HistoryValue::Plain(username));
            }
        }
        if let Some(url) = req.url {
            if url != entry.url {
                let old = HistoryValue::Plain(entry.url.clone());
                entry.url = url.clone();
                entry.record_history("url", old, HistoryValue::Plain(url));
            }
        }
        if let Some(notes) = req.notes {
            let old = entry.notes.clone().unwrap_or_default();
            if notes != old {
                entry.record_history(
                    "notes",
                    if old.is_empty() {
                        HistoryValue::None
                    } else {
                        HistoryValue::Plain(old)
                    },
                    HistoryValue::Plain(notes.clone()),
                );
                entry.notes = Some(notes);
            }
        }
        if req.clear_notes.unwrap_or(false) && entry.notes.is_some() {
            entry.record_history(
                "notes",
                HistoryValue::Plain(entry.notes.clone().unwrap_or_default()),
                HistoryValue::None,
            );
            entry.notes = None;
        }
        if let Some(tags) = req.tags {
            if tags != entry.tags {
                entry.record_history(
                    "tags",
                    HistoryValue::Plain(entry.tags.join(", ")),
                    HistoryValue::Plain(tags.join(", ")),
                );
                entry.tags = tags;
            }
        }
        if let Some(fav) = req.favorite {
            if fav != entry.favorite {
                entry.record_history(
                    "favorite",
                    HistoryValue::Plain(entry.favorite.to_string()),
                    HistoryValue::Plain(fav.to_string()),
                );
                entry.favorite = fav;
            }
        }
        if let Some(exp) = req.expiry_days {
            if Some(exp) != entry.expiry_days {
                entry.record_history(
                    "expiry",
                    entry
                        .expiry_days
                        .map(|d| HistoryValue::Plain(d.to_string()))
                        .unwrap_or(HistoryValue::None),
                    HistoryValue::Plain(exp.to_string()),
                );
                entry.expiry_days = Some(exp);
            }
        }
        if req.clear_icon.unwrap_or(false) {
            if entry.icon_url.is_some() {
                entry.record_history(
                    "icon",
                    HistoryValue::Plain(entry.icon_url.clone().unwrap_or_default()),
                    HistoryValue::None,
                );
                entry.icon_url = None;
            }
        } else if let Some(icon) = req.icon_url {
            if Some(&icon) != entry.icon_url.as_ref() {
                entry.record_history(
                    "icon",
                    entry
                        .icon_url
                        .clone()
                        .map(HistoryValue::Plain)
                        .unwrap_or(HistoryValue::None),
                    HistoryValue::Plain(icon.clone()),
                );
                entry.icon_url = Some(icon);
            }
        }
        if req.clear_folder.unwrap_or(false) {
            if entry.folder_id.is_some() {
                entry.record_history(
                    "folder",
                    HistoryValue::Plain(entry.folder_id.clone().unwrap_or_default()),
                    HistoryValue::None,
                );
                entry.folder_id = None;
            }
        } else if let Some(fid) = req.folder_id {
            if Some(&fid) != entry.folder_id.as_ref() {
                entry.record_history(
                    "folder",
                    entry
                        .folder_id
                        .clone()
                        .map(HistoryValue::Plain)
                        .unwrap_or(HistoryValue::None),
                    HistoryValue::Plain(fid.clone()),
                );
                entry.folder_id = Some(fid);
            }
        }

        // Update custom fields
        if let Some(fields) = req.custom_fields {
            if let Some(tier_key) = tier_key_opt {
                let crypto = VaultCrypto::new(tier_key);
                let old_fields = entry.custom_fields.clone();
                let new_labels: Vec<String> = fields.iter().map(|f| f.label.clone()).collect();
                let mut changed_labels: Vec<String> = Vec::new();
                let mut new_fields = Vec::new();

                for f in fields {
                    let previous = old_fields
                        .iter()
                        .find(|old| old.label == f.label)
                        .and_then(|old| match old.kind {
                            CustomFieldType::Hidden => serde_json::from_value::<EncryptedBlob>(
                                old.value.clone(),
                            )
                            .ok()
                            .and_then(|blob| {
                                crypto.decrypt_str(&blob).ok().map(|s| s.to_string())
                            }),
                            CustomFieldType::Boolean => {
                                old.value.as_bool().map(|b| b.to_string())
                            }
                            CustomFieldType::Text => {
                                old.value.as_str().map(|s| s.to_string())
                            }
                        });
                    if previous.as_deref() != Some(f.value.as_str()) {
                        changed_labels.push(f.label.clone());
                    }

                    let value_json = match f.kind {
                        CustomFieldType::Hidden => {
                            let blob = crypto.encrypt_str(&f.value).map_err(|e| e.to_string())?;
                            serde_json::to_value(blob).map_err(|e| e.to_string())?
                        }
                        CustomFieldType::Boolean => serde_json::Value::Bool(f.value == "true"),
                        CustomFieldType::Text => serde_json::Value::String(f.value),
                    };
                    new_fields.push(CustomField {
                        id: uuid::Uuid::new_v4().to_string(),
                        label: f.label,
                        kind: f.kind,
                        value: value_json,
                    });
                }

                for old in &old_fields {
                    if !new_labels.contains(&old.label) {
                        entry.record_history(
                            &format!("custom:{}", old.label),
                            HistoryValue::Redacted,
                            HistoryValue::None,
                        );
                    }
                }
                for label in &changed_labels {
                    if new_labels.contains(label) {
                        entry.record_history(
                            &format!("custom:{}", label),
                            HistoryValue::Redacted,
                            HistoryValue::Redacted,
                        );
                    }
                }

                entry.custom_fields = new_fields;
            }
        }

        // Update TOTP
        if req.clear_totp.unwrap_or(false) {
            entry.totp_secret = None;
            entry.totp_config = None;
            entry.record_history("totp", HistoryValue::Redacted, HistoryValue::None);
        } else if let Some(totp_input) = req.totp_input {
            if let Some(tier_key) = tier_key_opt {
                let crypto = VaultCrypto::new(tier_key);
                let (secret_b32, kind, digits, period, algo, pin_required) =
                    resolve_totp_input(&totp_input, req.totp_pin.as_deref())
                        .map_err(|e| e.to_string())?;
                let (kind, digits, period, algo, pin_required) =
                    if let Some(override_kind) = req.totp_kind {
                        totp_params_for_kind(override_kind)
                    } else {
                        (kind, digits, period, algo, pin_required)
                    };
                let mut payload = secret_b32;
                if let Some(pin) = &req.totp_pin {
                    payload = format!("{}\u{0}{}", payload, pin);
                }
                let blob = crypto.encrypt_str(&payload).map_err(|e| e.to_string())?;
                entry.totp_secret = Some(blob);
                entry.totp_config = Some(TotpConfigData {
                    kind,
                    digits,
                    period,
                    algorithm: algo,
                    pin_required,
                });
                entry.record_history("totp", HistoryValue::Redacted, HistoryValue::Redacted);
            }
        }

        entry.touch();
    }
    st.save()
}

/// Quick helper for just updating the icon without touching anything else.
/// Used by the icon picker button in EntryDetail.
#[tauri::command]
fn set_icon(
    entry_id: String,
    icon_url: Option<String>,
    state: State<SharedState>,
) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    {
        let vault = st.vault_mut()?;
        let entry = vault.get_entry_mut(&entry_id).ok_or("Entry not found")?;
        if entry.icon_url != icon_url {
            entry.record_history(
                "icon",
                entry
                    .icon_url
                    .clone()
                    .map(HistoryValue::Plain)
                    .unwrap_or(HistoryValue::None),
                icon_url
                    .clone()
                    .map(HistoryValue::Plain)
                    .unwrap_or(HistoryValue::None),
            );
            entry.icon_url = icon_url;
            entry.touch();
        }
    }
    st.save()
}

// ── Entry history ──────────────────────────────────────────────────────────────

/// Returns the full edit history for an entry, most-recent first.
/// Records older than 365 days are automatically pruned when new mutations happen;
/// this call returns whatever is stored (which may include older records if the
/// entry hasn't been mutated since the cutoff was introduced).
#[tauri::command]
fn list_entry_history(
    entry_id: String,
    app: AppHandle,
    state: State<SharedState>,
) -> Result<Vec<HistoryRecord>, String> {
    let mut st = state.lock().unwrap();
    auto_lock_gate(&mut st, &app)?;
    let vault = st.vault()?;
    let entry = vault.get_entry(&entry_id).ok_or("Entry not found")?;
    let mut records = entry.history.clone();
    records.sort_by(|a, b| b.timestamp.cmp(&a.timestamp));
    Ok(records)
}

/// Clear all history for a single entry (user privacy wipe).
#[tauri::command]
fn clear_entry_history(entry_id: String, state: State<SharedState>) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    {
        let vault = st.vault_mut()?;
        let entry = vault.get_entry_mut(&entry_id).ok_or("Entry not found")?;
        entry.history.clear();
    }
    st.save()
}

// ── Attachments ────────────────────────────────────────────────────────────────

#[derive(Serialize)]
struct AttachmentMeta {
    id: String,
    filename: String,
    mime_type: String,
    size: u64,
}

/// List attachment metadata for an entry (no file data, lazy loaded).
#[tauri::command]
fn list_attachments(
    entry_id: String,
    app: AppHandle,
    state: State<SharedState>,
) -> Result<Vec<AttachmentMeta>, String> {
    let mut st = state.lock().unwrap();
    auto_lock_gate(&mut st, &app)?;
    let vault = st.vault()?;
    let entry = vault.get_entry(&entry_id).ok_or("Entry not found")?;
    Ok(entry
        .attachments
        .iter()
        .map(|a| AttachmentMeta {
            id: a.id.clone(),
            filename: a.filename.clone(),
            mime_type: a.mime_type.clone(),
            size: a.size,
        })
        .collect())
}

/// Download (decrypt) a single attachment and return its bytes as base64.
/// The frontend turns this back into a Blob and triggers a browser download.
#[tauri::command]
fn get_attachment_data(
    entry_id: String,
    attachment_id: String,
    app: AppHandle,
    state: State<SharedState>,
) -> Result<String, String> {
    let mut st = state.lock().unwrap();
    auto_lock_gate(&mut st, &app)?;
    let tier_key = {
        let vault = st.vault()?;
        let entry = vault.get_entry(&entry_id).ok_or("Entry not found")?;
        st.tier_key(entry.tier)?
    };
    let vault = st.vault()?;
    let entry = vault.get_entry(&entry_id).ok_or("Entry not found")?;
    let att = entry
        .attachments
        .iter()
        .find(|a| a.id == attachment_id)
        .ok_or("Attachment not found")?;
    let crypto = VaultCrypto::new(tier_key);
    let bytes = crypto.decrypt_bytes(&att.data).map_err(|e| e.to_string())?;
    Ok(base64_encode(&bytes))
}

fn base64_encode(bytes: &[u8]) -> String {
    use std::io::Write;
    // Use base64 crate via the base32 dep isn't available, use standard encoding
    // The base64 alphabet: A-Z a-z 0-9 + /
    const TABLE: &[u8] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = Vec::with_capacity(((bytes.len() + 2) / 3) * 4);
    let mut i = 0;
    while i + 2 < bytes.len() {
        let b0 = bytes[i] as usize;
        let b1 = bytes[i + 1] as usize;
        let b2 = bytes[i + 2] as usize;
        out.push(TABLE[(b0 >> 2) & 0x3f]);
        out.push(TABLE[((b0 << 4) | (b1 >> 4)) & 0x3f]);
        out.push(TABLE[((b1 << 2) | (b2 >> 6)) & 0x3f]);
        out.push(TABLE[b2 & 0x3f]);
        i += 3;
    }
    if i < bytes.len() {
        let b0 = bytes[i] as usize;
        let b1 = if i + 1 < bytes.len() {
            bytes[i + 1] as usize
        } else {
            0
        };
        out.push(TABLE[(b0 >> 2) & 0x3f]);
        out.push(TABLE[((b0 << 4) | (b1 >> 4)) & 0x3f]);
        if i + 1 < bytes.len() {
            out.push(TABLE[(b1 << 2) & 0x3f]);
        } else {
            out.push(b'=');
        }
        out.push(b'=');
    }
    String::from_utf8(out).unwrap_or_default()
}

fn base64_decode(s: &str) -> Result<Vec<u8>, String> {
    let s = s.trim();
    let mut out = Vec::with_capacity(s.len() * 3 / 4);
    let chars: Vec<u8> = s.bytes().filter(|&b| b != b'\n' && b != b'\r').collect();
    let mut i = 0;
    let decode_char = |c: u8| -> Result<u8, String> {
        match c {
            b'A'..=b'Z' => Ok(c - b'A'),
            b'a'..=b'z' => Ok(c - b'a' + 26),
            b'0'..=b'9' => Ok(c - b'0' + 52),
            b'+' => Ok(62),
            b'/' => Ok(63),
            b'=' => Ok(0),
            _ => Err(format!("Invalid base64 char: {}", c as char)),
        }
    };
    while i + 3 < chars.len() {
        let b0 = decode_char(chars[i])?;
        let b1 = decode_char(chars[i + 1])?;
        let b2 = decode_char(chars[i + 2])?;
        let b3 = decode_char(chars[i + 3])?;
        out.push((b0 << 2) | (b1 >> 4));
        if chars[i + 2] != b'=' {
            out.push((b1 << 4) | (b2 >> 2));
        }
        if chars[i + 3] != b'=' {
            out.push((b2 << 6) | b3);
        }
        i += 4;
    }
    Ok(out)
}

/// Add an attachment to an entry. The frontend sends the file as a base64 string
/// (read from disk via the Tauri fs API). We decrypt+validate, then re-encrypt
/// with the entry's tier key and store it in the vault.
#[tauri::command]
fn add_attachment(
    entry_id: String,
    filename: String,
    mime_type: String,
    data_b64: String,
    state: State<SharedState>,
) -> Result<String, String> {
    let raw = base64_decode(&data_b64)?;
    if raw.len() > 25 * 1024 * 1024 {
        return Err("Attachment too large, maximum size is 25 MB.".into());
    }
    let mut st = state.lock().unwrap();
    let size = raw.len() as u64;
    let tier_key = {
        let vault = st.vault()?;
        let entry = vault.get_entry(&entry_id).ok_or("Entry not found")?;
        st.tier_key(entry.tier)?
    };
    let crypto = VaultCrypto::new(tier_key);
    let encrypted = crypto.encrypt_bytes(&raw).map_err(|e| e.to_string())?;
    let att_id = uuid::Uuid::new_v4().to_string();
    {
        let vault = st.vault_mut()?;
        let entry = vault.get_entry_mut(&entry_id).ok_or("Entry not found")?;
        entry.attachments.push(Attachment {
            id: att_id.clone(),
            filename,
            mime_type,
            size,
            data: encrypted,
        });
        entry.touch();
        entry.record_history(
            "attachment_added",
            HistoryValue::None,
            HistoryValue::Plain(att_id.clone()),
        );
    }
    st.save()?;
    Ok(att_id)
}

/// Remove an attachment from an entry.
#[tauri::command]
fn delete_attachment(
    entry_id: String,
    attachment_id: String,
    state: State<SharedState>,
) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    {
        let vault = st.vault_mut()?;
        let entry = vault.get_entry_mut(&entry_id).ok_or("Entry not found")?;
        let before = entry.attachments.len();
        entry.attachments.retain(|a| a.id != attachment_id);
        if entry.attachments.len() == before {
            return Err("Attachment not found".into());
        }
        entry.touch();
        entry.record_history(
            "attachment_removed",
            HistoryValue::Plain(attachment_id),
            HistoryValue::None,
        );
    }
    st.save()
}

// ── Import ─────────────────────────────────────────────────────────────────────

#[derive(Deserialize)]
struct ImportRequest {
    format: String, // "bitwarden_json" | "lastpass_csv" | "mithrad_json"
    data: String,   // raw file content (text)
    tier: Tier,
}

#[derive(Serialize)]
struct ImportResult {
    imported: usize,
    skipped: usize,
    errors: Vec<String>,
}

#[tauri::command]
fn import_entries(req: ImportRequest, state: State<SharedState>) -> Result<ImportResult, String> {
    let parsed = match req.format.as_str() {
        "bitwarden_json" => parse_bitwarden_json(&req.data),
        "lastpass_csv" => parse_lastpass_csv(&req.data),
        "mithrad_json" => parse_mithrad_json(&req.data),
        "1password_csv" => parse_1password_csv(&req.data),
        "1password_1pux" => parse_1password_1pux_json(&req.data),
        f => return Err(format!("Unknown import format: {}", f)),
    }?;

    let mut st = state.lock().unwrap();
    let mut imported = 0usize;
    let mut skipped = 0usize;
    let mut errors = Vec::new();
    let tier_key = st.tier_key(req.tier)?;

    for entry in parsed {
        if entry.title.is_empty() && entry.password.is_empty() {
            skipped += 1;
            continue;
        }
        let crypto = VaultCrypto::new(tier_key);
        let enc_pw = match crypto.encrypt_str(&entry.password) {
            Ok(e) => e,
            Err(e) => {
                errors.push(format!("Failed to encrypt '{}': {}", entry.title, e));
                continue;
            }
        };
        let mut new_entry =
            crate::vault::Entry::new(req.tier, entry.title, entry.username, enc_pw, entry.url);
        new_entry.notes = entry.notes;
        new_entry.tags = entry.tags;
        new_entry.favorite = entry.favorite;
        // Import TOTP if present. Previously stored `entry.totp_uri` (the
        // whole "otpauth://..." string, when the source format provided
        // one) DIRECTLY as totp_secret -- but get_totp (below) expects
        // totp_secret to hold ONLY the bare base32 secret, with kind/
        // digits/period/algorithm held separately in totp_config; it
        // decrypts totp_secret and feeds it straight into
        // TotpConfig::from_base32() with no URI parsing at all. Storing a
        // full URI string there meant base32-decoding characters like
        // ':', '/', '?', '=', '&' -- either failing outright or silently
        // producing a garbage secret that generates codes matching
        // nothing, for every entry with a TOTP secret imported from any
        // of the four supported formats. Never caught because a
        // successful-looking import doesn't reveal a broken TOTP secret
        // until someone actually tries to use it, likely while trying to
        // log in. Fixed by reusing resolve_totp_input -- the exact same
        // parsing this file already uses correctly for the single-entry
        // "add TOTP" path (see req.totp_input handling above) -- so both
        // import and manual entry go through identical, already-relied-
        // upon logic instead of two diverging implementations.
        if let Some(uri) = entry.totp_uri {
            if !uri.is_empty() {
                if let Ok((secret_b32, kind, digits, period, algo, pin_required)) =
                    resolve_totp_input(&uri, None)
                {
                    if let Ok(enc) = crypto.encrypt_str(&secret_b32) {
                        new_entry.totp_secret = Some(enc);
                        new_entry.totp_config = Some(TotpConfigData {
                            kind,
                            digits,
                            period,
                            algorithm: algo,
                            pin_required,
                        });
                    }
                } else {
                    errors.push(format!(
                        "Could not import TOTP for '{}' -- the rest of the entry was imported.",
                        new_entry.title
                    ));
                }
            }
        }
        match st.vault_mut() {
            Ok(v) => {
                v.add_entry(new_entry);
                imported += 1;
            }
            Err(e) => {
                errors.push(e);
                break;
            }
        }
    }
    st.save()?;
    Ok(ImportResult {
        imported,
        skipped,
        errors,
    })
}

// ── Export ─────────────────────────────────────────────────────────────────────

#[derive(Deserialize)]
struct ExportRequest {
    tier: Tier,
    format: String, // "json" | "csv"
}

/// Export vault entries for a tier as JSON or CSV (plaintext passwords).
/// Returns the file content as a string, the frontend triggers a file-save dialog.
/// The UI MUST show a clear warning before calling this command.
#[tauri::command]
fn export_entries(
    req: ExportRequest,
    app: AppHandle,
    state: State<SharedState>,
) -> Result<String, String> {
    let mut st = state.lock().unwrap();
    auto_lock_gate(&mut st, &app)?;
    let tier_key = st.tier_key(req.tier)?;
    let crypto = VaultCrypto::new(tier_key);
    let vault = st.vault()?;

    let mut out_entries = Vec::new();
    for entry in vault.entries_in_tier(req.tier) {
        let full_entry = vault.get_entry(&entry.id);
        let password = full_entry
            .and_then(|e| crypto.decrypt_str(&e.password).ok())
            .map(|p| p.to_string())
            .unwrap_or_else(|| "<decrypt error>".into());
        out_entries.push(ExportEntry {
            title: entry.title.clone(),
            username: entry.username.clone(),
            password,
            url: entry.url.clone(),
            notes: entry.notes.clone(),
            tags: entry.tags.clone(),
            favorite: entry.favorite,
            totp_uri: None, // TOTP secrets not included in export for security
        });
    }

    match req.format.as_str() {
        "json" => Ok(build_plain_json_export(&out_entries)),
        "csv" => Ok(build_csv_export(&out_entries)),
        f => Err(format!("Unknown export format: {}", f)),
    }
}

// ── Wipe commands ──────────────────────────────────────────────────────────────

#[tauri::command]
fn wipe_tier(tier: Tier, state: State<SharedState>) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    st.vault_mut()?.wipe_tier(tier, false);
    st.save()
}

#[tauri::command]
fn global_panic(state: State<SharedState>) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    st.vault_mut()?.global_panic_wipe();

    // If any decoy-tagged entries survived, keep this now-decoy-only
    // vault and save it back under the SAME master key, unlike the
    // Flutter app's covert suffix trigger, this only ever runs from an
    // explicit tray click during an already-unlocked session, so the
    // real password is already known here; no stripped-suffix trick
    // needed to establish a new one. If nothing survived (no decoys were
    // ever configured), there's nothing to show, so fall back to the
    // original behavior: drop everything and delete the file for real.
    if st.vault()?.is_completely_empty() {
        st.vault = None;
        if let Some(mut key) = st.master_key.take() {
            use zeroize::Zeroize;
            key.zeroize();
        }
        let _ = fs::remove_file(&st.vault_path);
        // A leftover decoy shadow or pending-sync mirror would betray that a
        // vault existed here, same cleanup discipline as the duress wipe.
        let _ = decoy_sync::remove_decoy_store(&st.vault_path);
        let _ = fs::remove_file(st.pending_sync_file_path());
        let _ = fs::remove_file(st.sync_conflicts_file_path());
    } else {
        st.save()?;
    }
    Ok(())
}

/// Factory reset: delete the current vault file and every trace of it (the
/// duress/decoy shadow, the pending-sync mirrors, and the vault's Family
/// Vaults registry entry), leaving the app exactly as it was before any
/// vault existed, the frontend drops to the first-launch create-vault
/// screen. Deliberately works while LOCKED: the motivating case is a vault
/// file that's already gone or unreadable while the app sits on a login
/// screen that can never succeed, where no unlock-gated command would be
/// reachable. It deletes nothing the user didn't already decide to delete,
/// the UI requires typing a confirmation phrase first, and it never
/// touches config.json (window/theme prefs survive a reset).
#[tauri::command]
fn factory_reset(state: State<SharedState>) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    st.lock_now();

    let _ = fs::remove_file(&st.vault_path);
    let _ = decoy_sync::remove_decoy_store(&st.vault_path);
    let _ = fs::remove_file(st.pending_sync_file_path());
    let _ = fs::remove_file(st.sync_conflicts_file_path());

    // Drop this vault's entry from the Family Vaults registry so the picker
    // doesn't list a file that no longer exists. Best-effort: a missing or
    // unreadable registry must not fail the reset.
    if let Some(data_dir) = st.vault_path.parent() {
        let mut registry = vault_registry::VaultRegistry::load(data_dir);
        if let Some(name) = st.vault_path.file_name().and_then(|s| s.to_str()) {
            registry.remove(name);
        }
        let _ = registry.save(data_dir);
    }

    Ok(())
}

// ── Chaos commands ─────────────────────────────────────────────────────────────

#[tauri::command]
fn feed_chaos(action: ChaosStep, state: State<SharedState>) -> Result<bool, String> {
    let mut st = state.lock().unwrap();
    let swapped = st.vault_mut()?.process_action(action);
    if swapped {
        st.save()?;
    }
    Ok(swapped)
}

// ── Password generator ─────────────────────────────────────────────────────────

#[tauri::command]
fn generate_password(opts: PasswordOptions, state: State<SharedState>) -> String {
    let mut st = state.lock().unwrap();
    st.pass_gen.generate(&opts)
}

#[tauri::command]
fn generate_diceware(word_count: usize, state: State<SharedState>) -> Vec<String> {
    let mut st = state.lock().unwrap();
    st.pass_gen.diceware(word_count)
}

#[tauri::command]
fn password_entropy(password: String) -> f64 {
    analytics::estimate_entropy_bits(&password)
}

// ── TOTP ───────────────────────────────────────────────────────────────────────

#[derive(Serialize)]
struct TotpResult {
    code: String,
    remaining: u64,
    period: u64,
}

#[tauri::command]
fn get_totp(entry_id: String, state: State<SharedState>) -> Result<TotpResult, String> {
    let st = state.lock().unwrap();
    let entry_tier = st
        .vault()?
        .get_entry(&entry_id)
        .ok_or("Entry not found")?
        .tier;
    let tier_key = st.tier_key(entry_tier)?;
    let vault = st.vault()?;
    let entry = vault.get_entry(&entry_id).ok_or("Entry not found")?;
    let secret_blob = entry.totp_secret.as_ref().ok_or("No TOTP for this entry")?;
    let cfg_data = entry.totp_config.clone().unwrap_or_default();

    let crypto = VaultCrypto::new(tier_key);
    let payload = crypto.decrypt_str(secret_blob).map_err(|e| e.to_string())?;

    let (secret_str, pin) = match payload.split_once('\u{0}') {
        Some((s, p)) => (s.to_string(), p.to_string()),
        None => (payload.to_string(), String::new()),
    };

    let cfg = match cfg_data.kind {
        TotpKind::Totp => {
            let algo = match cfg_data.algorithm.as_str() {
                "SHA256" => TotpAlgorithm::Sha256,
                "SHA512" => TotpAlgorithm::Sha512,
                _ => TotpAlgorithm::Sha1,
            };
            TotpConfig::from_base32(&secret_str, cfg_data.digits, cfg_data.period, algo)
        }
        TotpKind::Steam => TotpConfig::steam(&secret_str),
        TotpKind::Yandex => TotpConfig::yandex(&secret_str, &pin),
        TotpKind::Motp => TotpConfig::motp(&secret_str, &pin),
    }
    .map_err(|e| e.to_string())?;

    Ok(TotpResult {
        code: cfg.generate_now().map_err(|e| e.to_string())?,
        remaining: cfg.seconds_remaining(),
        period: cfg.period,
    })
}

/// Generate the current OTP code for an entry and copy it to the clipboard,
/// auto-clearing after the same delay as passwords/usernames. Mirrors
/// `get_totp` but never returns the code to the frontend, keeps 2FA codes
/// out of JS-reachable memory/logs just like passwords.
#[tauri::command]
fn copy_totp(
    entry_id: String,
    app: AppHandle,
    state: State<SharedState>,
) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    auto_lock_gate(&mut st, &app)?;

    let entry_tier = st
        .vault()?
        .get_entry(&entry_id)
        .ok_or("Entry not found")?
        .tier;
    let tier_key = st.tier_key(entry_tier)?;
    let vault = st.vault()?;
    let entry = vault.get_entry(&entry_id).ok_or("Entry not found")?;
    let secret_blob = entry.totp_secret.as_ref().ok_or("No TOTP for this entry")?;
    let cfg_data = entry.totp_config.clone().unwrap_or_default();

    let crypto = VaultCrypto::new(tier_key);
    let payload = crypto.decrypt_str(secret_blob).map_err(|e| e.to_string())?;

    let (secret_str, pin) = match payload.split_once('\u{0}') {
        Some((s, p)) => (s.to_string(), p.to_string()),
        None => (payload.to_string(), String::new()),
    };

    let cfg = match cfg_data.kind {
        TotpKind::Totp => {
            let algo = match cfg_data.algorithm.as_str() {
                "SHA256" => TotpAlgorithm::Sha256,
                "SHA512" => TotpAlgorithm::Sha512,
                _ => TotpAlgorithm::Sha1,
            };
            TotpConfig::from_base32(&secret_str, cfg_data.digits, cfg_data.period, algo)
        }
        TotpKind::Steam => TotpConfig::steam(&secret_str),
        TotpKind::Yandex => TotpConfig::yandex(&secret_str, &pin),
        TotpKind::Motp => TotpConfig::motp(&secret_str, &pin),
    }
    .map_err(|e| e.to_string())?;

    let code = cfg.generate_now().map_err(|e| e.to_string())?;
    st.clipboard
        .copy_and_schedule_clear(&code)
        .map_err(|e| e.to_string())?;
    st.auto_lock.record_activity();
    Ok(())
}

// ── Analytics / security report ────────────────────────────────────────────────

#[tauri::command]
fn security_report(tier: Tier, state: State<SharedState>) -> Result<SecurityReport, String> {
    let st = state.lock().unwrap();
    let tier_key = st.tier_key(tier)?;
    let crypto = VaultCrypto::new(tier_key);

    let vault = st.vault()?;
    let slot_idx = vault.slot_for_tier(tier);
    let entries = &vault.slots[slot_idx];

    let mut decrypted = HashMap::new();
    for entry in entries {
        if let Ok(pw) = crypto.decrypt_str(&entry.password) {
            decrypted.insert(entry.id.clone(), pw.to_string());
        }
    }

    Ok(build_report(tier, entries, &decrypted))
}

#[tauri::command]
fn suggest_strong_password() -> String {
    analytics::suggest_replacement()
}

// ── Auto-lock status ───────────────────────────────────────────────────────────

#[tauri::command]
fn lock_status(state: State<SharedState>) -> bool {
    state.lock().unwrap().is_unlocked()
}

/// Returns the vault's identity fingerprint phrase (5 words, derived from
/// the master key) for visual verification between devices/backups. Requires
/// a fully unlocked vault, the phrase is never derivable while locked.
#[tauri::command]
fn vault_fingerprint_phrase(state: State<SharedState>) -> Result<String, String> {
    let st = state.lock().unwrap();
    let key = st.master_key()?;
    Ok(fingerprint::fingerprint_phrase(key))
}

#[tauri::command]
fn set_auto_lock_timeout(seconds: u64, state: State<SharedState>) {
    let mut st = state.lock().unwrap();
    st.auto_lock = AutoLock::new(seconds);
}

/// Cheap heartbeat from the UI: typing, clicking and scrolling count as
/// activity even when they don't trigger an entry command (search filtering
/// and tier switching are local, for example). No-op while locked.
#[tauri::command]
fn record_activity(state: State<SharedState>) {
    let st = state.lock().unwrap();
    if st.is_unlocked() {
        st.auto_lock.record_activity();
    }
}

// ── Application menu (File / Edit / View / Config / Help) ──────────────────────
//
// Every accelerator below maps 1:1 to the shortcuts from the product spec.
// Menu clicks for actions that need frontend/UI state (selected entry,
// current screen, zoom level, theme, etc.) are forwarded to the webview as
// a "menu" event with the menu item's id as payload, the frontend's
// shortcut dispatcher decides what to do (and safely no-ops if there's
// nothing to act on, e.g. "Copy Password" with no entry selected).
// Window-chrome and lock/quit actions that don't need frontend state are
// handled entirely here in Rust.

fn build_menu() -> Menu {
    let file = Submenu::new(
        "File",
        Menu::new()
            .add_item(
                CustomMenuItem::new("new_entry", "New Login Entry").accelerator("CmdOrCtrl+N"),
            )
            .add_native_item(MenuItem::Separator)
            .add_item(CustomMenuItem::new("save", "Save").accelerator("CmdOrCtrl+S"))
            .add_native_item(MenuItem::Separator)
            .add_item(CustomMenuItem::new("import_export", "Import / Export..."))
            .add_native_item(MenuItem::Separator)
            .add_item(CustomMenuItem::new("factory_reset", "Factory Reset..."))
            .add_native_item(MenuItem::Separator)
            .add_item(CustomMenuItem::new("lock", "Lock Vault").accelerator("CmdOrCtrl+L"))
            .add_native_item(MenuItem::Separator)
            .add_item(CustomMenuItem::new("quit", "Quit Mithrad").accelerator("CmdOrCtrl+Q")),
    );

    let edit = Submenu::new(
        "Edit",
        Menu::new()
            .add_native_item(MenuItem::Undo)
            .add_native_item(MenuItem::Redo)
            .add_native_item(MenuItem::Separator)
            .add_native_item(MenuItem::Cut)
            .add_native_item(MenuItem::Copy)
            .add_native_item(MenuItem::Paste)
            .add_native_item(MenuItem::SelectAll)
            .add_native_item(MenuItem::Separator)
            .add_item(
                CustomMenuItem::new("copy_username", "Copy Username").accelerator("CmdOrCtrl+U"),
            )
            .add_item(
                CustomMenuItem::new("copy_password", "Copy Password").accelerator("CmdOrCtrl+P"),
            )
            .add_item(CustomMenuItem::new("copy_totp", "Copy 2FA Code").accelerator("CmdOrCtrl+T")),
    );

    let view = Submenu::new(
        "View",
        Menu::new()
            .add_item(CustomMenuItem::new("focus_search", "Search").accelerator("CmdOrCtrl+F"))
            .add_item(
                CustomMenuItem::new("open_generator", "Password Generator")
                    .accelerator("CmdOrCtrl+G"),
            )
            .add_native_item(MenuItem::Separator)
            .add_item(CustomMenuItem::new("zoom_in", "Zoom In"))
            .add_item(CustomMenuItem::new("zoom_out", "Zoom Out"))
            .add_item(CustomMenuItem::new("zoom_reset", "Reset Zoom"))
            .add_native_item(MenuItem::Separator)
            .add_item(
                CustomMenuItem::new("toggle_fullscreen", "Toggle Fullscreen").accelerator("F11"),
            )
            .add_item(CustomMenuItem::new("cycle_theme", "Cycle Theme").accelerator("F2"))
            .add_native_item(MenuItem::Separator)
            .add_item(CustomMenuItem::new("reload", "Lock && Reload").accelerator("CmdOrCtrl+R")),
    );

    let window_menu = Submenu::new(
        "Window",
        Menu::new()
            .add_item(CustomMenuItem::new("minimize", "Minimize").accelerator("CmdOrCtrl+M"))
            .add_item(
                CustomMenuItem::new("hide_to_tray", "Hide to Tray")
                    .accelerator("CmdOrCtrl+Shift+M"),
            )
            .add_item(
                CustomMenuItem::new("always_on_top", "Always on Top")
                    .accelerator("CmdOrCtrl+Shift+T"),
            )
            .add_native_item(MenuItem::Separator)
            .add_item(
                CustomMenuItem::new("close_window", "Close to Tray").accelerator("CmdOrCtrl+W"),
            ),
    );

    let config_menu = Submenu::new(
        "Config",
        Menu::new()
            .add_item(CustomMenuItem::new("open_settings", "Settings"))
            .add_item(CustomMenuItem::new(
                "open_change_password",
                "Change Master Password",
            ))
            .add_item(CustomMenuItem::new(
                "open_security_report",
                "Security Report",
            )),
    );

    let help = Submenu::new(
        "Help",
        Menu::new()
            .add_item(CustomMenuItem::new("help_github", "Mithrad on GitHub"))
            .add_item(CustomMenuItem::new(
                "help_issue",
                "Report an Issue / Feedback",
            ))
            .add_item(CustomMenuItem::new("help_follow", "Follow the Developer"))
            .add_native_item(MenuItem::Separator)
            .add_item(CustomMenuItem::new("check_updates", "Check for Updates..."))
            .add_item(CustomMenuItem::new("go_to_webvault", "Go to WebVault"))
            .add_native_item(MenuItem::Separator)
            .add_item(CustomMenuItem::new("troubleshoot", "Troubleshooting"))
            .add_item(CustomMenuItem::new("open_about", "About Mithrad")),
    );

    Menu::new()
        .add_submenu(file)
        .add_submenu(edit)
        .add_submenu(view)
        .add_submenu(window_menu)
        .add_submenu(config_menu)
        .add_submenu(help)
}

/// Hide the main window to the tray, locking the vault first if configured.
/// Shared by the close-to-tray window handler, the "Hide to Tray" menu item,
/// and the system tray "Lock & Hide" action.
fn hide_window_and_maybe_lock(app: &AppHandle, state: &SharedState) {
    {
        let mut st = state.lock().unwrap();
        if st.config.lock_on_hide {
            st.lock_now();
        }
    }
    if let Some(window) = app.get_window("main") {
        let _ = window.hide();
    }
    let _ = app.emit_all("vault-locked", ());
}

// ── System tray ────────────────────────────────────────────────────────────────

fn build_tray() -> SystemTray {
    let show = CustomMenuItem::new("show".to_string(), "Show Mithrad");
    let lock = CustomMenuItem::new("lock".to_string(), "Lock Vault");
    let panic_ = CustomMenuItem::new("panic".to_string(), "⚠ Global Panic Wipe");
    let quit = CustomMenuItem::new("quit".to_string(), "Quit");
    let menu = SystemTrayMenu::new()
        .add_item(show)
        .add_native_item(SystemTrayMenuItem::Separator)
        .add_item(lock)
        .add_native_item(SystemTrayMenuItem::Separator)
        .add_item(panic_)
        .add_native_item(SystemTrayMenuItem::Separator)
        .add_item(quit);
    SystemTray::new().with_menu(menu)
}

// ── LAN sync (family vaults) ─────────────────────────────────────────────
//
// Wires sync::service into Tauri commands. HONEST GAP, flagged rather
// than papered over: `sync_approve_queue_item` below signs off on a
// pending change and pushes the signed approval back to the device that
// proposed it, and that part is complete -- but ACTUALLY APPLYING an
// approved change to this device's own vault (decrypting the queue
// item's payload into a real, tier-encrypted Entry and calling the
// equivalent of add_entry/update_entry/delete_entry) is not implemented
// here. Discovered only while writing this: entries aren't encrypted
// under one flat "vault master key" the way QueueItem's payload
// currently assumes -- they're encrypted per TIER (see tier_key() /
// add_entry() above, which derives a distinct key per tier and
// encrypts fields like the password individually, not the whole entry
// as one blob). Reconciling QueueItem's payload format against that
// scheme is real additional design work, not a small wiring gap, and
// doing it without the ability to compile or run any of this would mean
// shipping unverified guesses at exactly the layer that decides what
// lands in someone's vault. Left as a clearly named next step
// (`apply_approved_queue_item`, unimplemented) rather than a silent gap.

#[tauri::command]
fn sync_start(
    display_name: String,
    state: State<SharedState>,
    app_handle: tauri::AppHandle,
) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    if st.sync_state.is_some() {
        return Ok(()); // already running
    }
    let data_dir = st
        .vault_path
        .parent()
        .ok_or("No data directory")?
        .to_path_buf();
    let sync_state = sync::service::SyncState::new(data_dir).map_err(|e| e.to_string())?;
    let shared = std::sync::Arc::new(std::sync::Mutex::new(sync_state));
    st.sync_state = Some(shared.clone());
    drop(st);

    // See periodic_pending_apply_drain's doc comment: the one
    // pending-sync-apply gap no command hook can close (a time-window
    // gate clearing from real time passing alone, no user action).
    let timer_app_handle = app_handle.clone();
    std::thread::spawn(move || periodic_pending_apply_drain(timer_app_handle));

    sync::service::start_background_services(shared, display_name, move |item| {
        apply_approved_queue_item_to_vault(item, &app_handle);
    })
    .map_err(|e| e.to_string())
}

/// Outcome of one attempt to apply a single approved queue item to this
/// device's own vault right now. Four-way because these are genuinely
/// different shapes that each need their own handling:
///
/// - StillPending: couldn't even TRY the apply -- the vault is locked,
/// or this item's specific tier isn't currently accessible (PIN-
/// gated and not yet verified this session, outside its configured
/// time window, travel-mode-hidden). Retryable: the exact same item
/// may well succeed later once that state changes.
/// - Conflict: the apply WAS attempted (an Update), and sync::apply
/// detected the target entry moved since the proposing device's
/// snapshot (see apply.rs's ApplyResult::Conflict). Not retryable by
/// just waiting -- the divergence doesn't resolve itself with time
/// the way StillPending's causes do -- but also not a failure to
/// drop: a human needs to pick a side. See AppState.sync_conflicts.
/// - Failed: the apply was actually attempted and sync::apply itself
/// returned an error (a malformed payload, the target entry already
/// gone). NOT retryable: the same input will fail identically every
/// time, so re-queuing it would just retry forever for no benefit.
///
/// Collapsing StillPending and Failed into one case is exactly what
/// produced the original "locked at the wrong moment -> lost forever, no
/// retry" gap -- see the history in this function's and
/// drain_pending_sync_applies's doc comments below. Conflict is newer
/// (added alongside sync Update support, see sync/apply.rs) but follows
/// the same principle: don't guess which bucket an outcome belongs in,
/// give it its own.
enum SyncApplyOutcome {
    Applied,
    StillPending,
    Conflict,
    Failed,
}

/// Attempts to apply a single approved queue item to the vault right
/// now, with no side effects on `st.pending_sync_applies`/`st.sync_
/// conflicts` -- callers decide what to do with the item based on the
/// outcome. Shared between the first-attempt path (apply_approved_queue_
/// item_to_vault, called the moment an approval arrives off the
/// network) and the retry path (drain_pending_sync_applies, called
/// after a later unlock/PIN-verify), so the two can't silently diverge
/// in how an apply attempt is judged.
fn try_apply_sync_item(st: &mut AppState, item: &sync::queue_item::QueueItem) -> SyncApplyOutcome {
    let tier_key = match st.tier_key(item.tier) {
        Ok(k) => k,
        Err(_) => return SyncApplyOutcome::StillPending, // vault locked, or this tier not currently accessible
    };
    let tier_crypto = VaultCrypto::new(tier_key);

    let vault = match st.vault_mut() {
        Ok(v) => v,
        Err(_) => return SyncApplyOutcome::StillPending,
    };

    match sync::apply::apply_approved_queue_item(item, &tier_crypto, vault) {
        Ok(sync::apply::ApplyResult::Applied) => SyncApplyOutcome::Applied,
        Ok(sync::apply::ApplyResult::Conflict) => SyncApplyOutcome::Conflict,
        Err(_) => SyncApplyOutcome::Failed,
    }
}

/// Retries every queue item deferred by a previous StillPending outcome.
/// Called after any state transition that could plausibly make one of
/// them applicable again: a full vault unlock (unlock_vault,
/// verify_auth_step, both when they report fully_unlocked), a
/// single-tier PIN verification (verify_tier_pin), a travel-mode
/// change (set_travel_mode, clear_travel_mode), a time-window edit
/// (set_tier_time_window), the access-policy expiry sweep
/// (get_access_policy, which the frontend polls/calls on navigation),
/// and a periodic background timer (periodic_pending_apply_drain) that
/// covers the one remaining case none of those commands can: a
/// time-window gate clearing purely because real time passed, with zero
/// user action to hook a call onto. Safe and cheap to call from all of
/// them unconditionally -- it's a no-op whenever the pending list is
/// empty, which is the common case, so there's no need to work out in
/// each call site which specific pending item (if any) that particular
/// transition might satisfy.
///
/// Also loads (once per vault_path, via ensure_pending_sync_loaded) and
/// re-persists (via persist_pending_sync) the list to/from disk on every
/// call -- see those methods' doc comments. Combined with the command
/// coverage above, this closes both gaps this function's doc comment
/// used to flag as explicitly NOT covered: time-window/travel-mode
/// clearing with no discrete event, and the list not surviving an app
/// restart while something was pending.
fn drain_pending_sync_applies(st: &mut AppState) {
    st.ensure_pending_sync_loaded();
    if st.pending_sync_applies.is_empty() {
        return;
    }
    let items = std::mem::take(&mut st.pending_sync_applies);
    let mut still_pending = Vec::new();
    let mut applied_any = false;

    for item in items {
        match try_apply_sync_item(st, &item) {
            SyncApplyOutcome::Applied => applied_any = true,
            SyncApplyOutcome::StillPending => still_pending.push(item),
            SyncApplyOutcome::Conflict => st.queue_sync_conflict(item),
            SyncApplyOutcome::Failed => {
                // Same swallow-and-drop as the first-attempt path below:
                // no UI to report to, and this exact input will fail
                // again identically forever, so re-queuing it would only
                // retry pointlessly.
            }
        }
    }

    st.pending_sync_applies = still_pending;
    st.persist_pending_sync();
    if applied_any {
        let _ = st.save();
    }
}

/// Runs on a background thread (the sync TCP listener), NOT inside a
/// Tauri command invocation -- reaches AppState via AppHandle::state(),
/// the standard Tauri pattern for exactly this ("managed state from a
/// thread that isn't handling a command right now"). See sync/apply.rs
/// for what's actually supported (Create + Delete only, not Update) and
/// why.
///
/// PREVIOUSLY a known, unhandled edge case: if the vault was locked (or
/// the item's tier wasn't currently accessible) at the exact moment an
/// approval arrived, the attempt failed and the change was simply lost
/// -- no retry, no pending-application queue. Fixed: a StillPending
/// outcome here now queues the item in `st.pending_sync_applies` (and
/// mirrors it to disk via persist_pending_sync, so it survives an app
/// restart too) instead of discarding it, and drain_pending_sync_applies
/// -- called from every unlock/PIN-verify/travel-mode/time-window
/// command, plus a periodic background timer for the pure-time-passing
/// case -- retries it the next time the vault or that tier becomes
/// accessible.
fn apply_approved_queue_item_to_vault(
    item: &sync::queue_item::QueueItem,
    app_handle: &tauri::AppHandle,
) {
    let state = app_handle.state::<SharedState>();
    let mut st = match state.lock() {
        Ok(guard) => guard,
        Err(_) => return, // poisoned -- nothing safe to do here
    };
    st.ensure_pending_sync_loaded();

    match try_apply_sync_item(&mut st, item) {
        SyncApplyOutcome::Applied => {
            let _ = st.save();
        }
        SyncApplyOutcome::StillPending => {
            // Avoid double-queuing the same item if this somehow fires
            // more than once for it (e.g. a retried network delivery)
            // before it's ever drained.
            if !st.pending_sync_applies.iter().any(|q| q.id == item.id) {
                st.pending_sync_applies.push(item.clone());
                st.persist_pending_sync();
            }
        }
        SyncApplyOutcome::Conflict => st.queue_sync_conflict(item.clone()),
        SyncApplyOutcome::Failed => {
            // Errors (malformed payload, entry already gone, etc.) are
            // swallowed here rather than surfaced anywhere -- this runs
            // on a background network thread with no UI to report to.
            // Not queued for retry: see SyncApplyOutcome's doc comment
            // for why that would be pointless for this category
            // specifically.
        }
    }
}

/// Background timer covering the one gap no command-hook can:
/// `drain_pending_sync_applies` gets called from every discrete state
/// change that could unblock a pending item (unlock, PIN verify, travel
/// mode toggled, a time window edited) -- but a time-window gate that
/// clears purely because real time passed, with no user action at all,
/// has no command to hook. Runs for the lifetime of the sync service
/// (started alongside it in sync_start, since there's nothing to drain
/// if sync was never engaged), checking once a minute. A minute of extra
/// latency on this specifically rare case (gated only by a clock, with
/// no other qualifying event happening to also occur in that window) is
/// a reasonable tradeoff against a more aggressive poll for something
/// this uncommon. Also runs the same travel-mode expiry sweep
/// get_access_policy does, so a travel-mode-hidden tier whose duration
/// expired doesn't sit hidden (and its pending items stuck) until the
/// user happens to open that screen.
fn periodic_pending_apply_drain(app_handle: tauri::AppHandle) {
    loop {
        std::thread::sleep(std::time::Duration::from_secs(60));
        let state = app_handle.state::<SharedState>();
        let mut st = match state.lock() {
            Ok(guard) => guard,
            Err(_) => return, // poisoned -- nothing safe to do, stop the timer
        };
        if let Ok(vault) = st.vault_mut() {
            vault.access_policy.expire_travel_mode_if_due();
        }
        drain_pending_sync_applies(&mut st);
    }
}

#[tauri::command]
fn sync_device_id(state: State<SharedState>) -> Result<String, String> {
    let st = state.lock().unwrap();
    let sync_state = st.sync_state.as_ref().ok_or("Sync not started")?;
    let ss = sync_state.lock().map_err(|_| "sync state poisoned")?;
    Ok(ss.identity.device_id.clone())
}

#[derive(Serialize)]
struct DiscoveredDeviceInfo {
    device_id: String,
    device_name: String,
    address: String,
    tcp_port: u16,
}

#[tauri::command]
fn sync_discovered_devices(state: State<SharedState>) -> Result<Vec<DiscoveredDeviceInfo>, String> {
    let st = state.lock().unwrap();
    let sync_state = st.sync_state.as_ref().ok_or("Sync not started")?;
    let ss = sync_state.lock().map_err(|_| "sync state poisoned")?;
    Ok(ss
        .discovered_devices()
        .into_iter()
        .map(|d| DiscoveredDeviceInfo {
            device_id: d.device_id,
            device_name: d.device_name,
            // IP only, deliberately -- d.address is a SocketAddr carrying the
            // UDP packet's EPHEMERAL source port, not the TCP listening port
            // (that's tcp_port, separately). Serializing the full SocketAddr
            // here was a real bug: the frontend combines this with tcp_port
            // as "${address}:${tcp_port}", which produced a malformed
            // three-part string like "192.168.1.5:54321:51824" when address
            // was the whole SocketAddr instead of just the IP. Caught while
            // writing sync_resolve_admin_address below and cross-checking
            // this existing command for the same pattern.
            address: d.address.ip().to_string(),
            tcp_port: d.tcp_port,
        })
        .collect())
}

/// Best-effort auto-resolution of the trusted admin's current network
/// address, mirroring lib/sync/sync_service.dart's pushLocalChange
/// exactly: look up which paired device is the admin (TrustedDeviceStore,
/// populated at pairing time -- not the bare LAN broadcast, which
/// carries no admin-status flag at all), then match its device_id
/// against who's currently discovered on the network. Returns None
/// (not an error) when there's no trusted admin yet, or when one exists
/// but isn't currently reachable -- callers should fall back to letting
/// the person enter an address manually in either case, same as before
/// this existed; this is a convenience layer on top of that, not a
/// replacement for it.
#[tauri::command]
fn sync_resolve_admin_address(state: State<SharedState>) -> Result<Option<String>, String> {
    let st = state.lock().unwrap();
    let data_dir = st
        .vault_path
        .parent()
        .ok_or("No data directory")?
        .to_path_buf();

    let admin = match sync::device_identity::TrustedDeviceStore::current_admin(&data_dir) {
        Some(a) => a,
        None => return Ok(None),
    };

    let sync_state = st.sync_state.as_ref().ok_or("Sync not started")?;
    let ss = sync_state.lock().map_err(|_| "sync state poisoned")?;
    let resolved = ss
        .discovered_devices()
        .into_iter()
        .find(|d| d.device_id == admin.device_id)
        .map(|d| format!("{}:{}", d.address.ip(), d.tcp_port));

    Ok(resolved)
}

#[tauri::command]
fn sync_is_admin_on_this_device(state: State<SharedState>) -> Result<bool, String> {
    let st = state.lock().unwrap();
    let data_dir = st
        .vault_path
        .parent()
        .ok_or("No data directory")?
        .to_path_buf();
    Ok(sync::admin_identity::AdminIdentity::exists_on_this_device(
        &data_dir,
    ))
}

#[tauri::command]
fn sync_generate_admin_identity(
    passphrase: String,
    state: State<SharedState>,
) -> Result<String, String> {
    let st = state.lock().unwrap();
    let data_dir = st
        .vault_path
        .parent()
        .ok_or("No data directory")?
        .to_path_buf();
    let kp = sync::admin_identity::AdminIdentity::generate_and_save(&data_dir, &passphrase)
        .map_err(|e| e.to_string())?;
    Ok(hex::encode(kp.public_key_bytes))
}

#[tauri::command]
fn sync_create_pairing_offer(
    passphrase: String,
    state: State<SharedState>,
) -> Result<String, String> {
    let mut st = state.lock().unwrap();
    let data_dir = st
        .vault_path
        .parent()
        .ok_or("No data directory")?
        .to_path_buf();
    let admin_kp = sync::admin_identity::AdminIdentity::unlock(&data_dir, &passphrase)
        .ok_or("Incorrect admin passphrase")?;

    let sync_state = st.sync_state.clone().ok_or("Sync not started")?;
    let mut ss = sync_state.lock().map_err(|_| "sync state poisoned")?;
    let offer = sync::pairing::PairingOffer::create(
        admin_kp.public_key_bytes,
        chrono::Duration::minutes(5),
    );
    let payload = offer.to_qr_payload();
    ss.active_pairing_offer = Some(offer);
    drop(ss);
    drop(st);
    Ok(payload)
}

#[tauri::command]
fn sync_pair_with_scanned_qr(
    qr_payload: String,
    display_name: String,
    state: State<SharedState>,
) -> Result<(), String> {
    let st = state.lock().unwrap();
    let sync_state = st.sync_state.clone().ok_or("Sync not started")?;
    let ss = sync_state.lock().map_err(|_| "sync state poisoned")?;
    let device_id = ss.identity.device_id.clone();

    let result = sync::service::pair_using_scanned_qr(&ss, &qr_payload, &device_id, &display_name)
        .map_err(|e| e.to_string());
    drop(ss);
    drop(st);
    result
}

#[tauri::command]
fn sync_pending_queue(
    state: State<SharedState>,
) -> Result<Vec<sync::queue_item::QueueItem>, String> {
    let st = state.lock().unwrap();
    let data_dir = st
        .vault_path
        .parent()
        .ok_or("No data directory")?
        .to_path_buf();
    Ok(sync::pending_queue_store::PendingQueueStore::load_all(
        &data_dir,
    ))
}

#[tauri::command]
fn sync_reject_queue_item(item_id: String, state: State<SharedState>) -> Result<(), String> {
    let st = state.lock().unwrap();
    let data_dir = st
        .vault_path
        .parent()
        .ok_or("No data directory")?
        .to_path_buf();
    sync::pending_queue_store::PendingQueueStore::remove(&data_dir, &item_id)
        .map_err(|e| e.to_string())
}

#[tauri::command]
fn sync_approve_queue_item(
    item_id: String,
    admin_passphrase: String,
    member_address: String,
    state: State<SharedState>,
) -> Result<(), String> {
    // Deliberately drop the AppState lock immediately after reading
    // data_dir, before Argon2 (~0.5-1s) and especially before the
    // network round-trip below (up to 5s, longer if the member device
    // is slow or briefly unreachable) -- this is the SAME lock every
    // other command in the app needs, so holding it here would freeze
    // the entire UI for the whole approval, not just this one action.
    let data_dir = {
        let st = state.lock().unwrap();
        st.vault_path
            .parent()
            .ok_or("No data directory")?
            .to_path_buf()
    };

    let admin_kp = sync::admin_identity::AdminIdentity::unlock(&data_dir, &admin_passphrase)
        .ok_or("Incorrect admin passphrase")?;

    let items = sync::pending_queue_store::PendingQueueStore::load_all(&data_dir);
    let item = items
        .into_iter()
        .find(|i| i.id == item_id)
        .ok_or("Item not found")?;

    let approval = sync::queue_item::QueueApproval::sign(&item, &admin_kp);
    let addr: std::net::SocketAddr = member_address.parse().map_err(|_| "Invalid address")?;
    sync::service::push_queue_approval(addr, &item, &approval).map_err(|e| e.to_string())?;

    sync::pending_queue_store::PendingQueueStore::remove(&data_dir, &item_id)
        .map_err(|e| e.to_string())
}

/// Propose sharing an ALREADY-LOCALLY-ADDED entry with paired devices via
/// sync. Deliberately separate from `add_entry` rather than folded into
/// it: this device's own copy already has the entry the normal way (the
/// caller must have already called `add_entry` for it) -- this command's
/// only job is packaging that same entry into a QueueItem and pushing it
/// to the admin for approval, so OTHER paired devices can eventually get
/// it too. Only carries the same "safe subset" of fields
/// `sync::apply::SyncEntryPayload` supports on the receiving end (see
/// that file for why custom fields and TOTP aren't included) -- silently
/// dropping fields sync can't carry yet would be worse than being
/// explicit that only the core fields propagate.

/// Resolves the admin's CURRENT network address for a sync_propose_*
/// call that didn't get one explicitly passed in. Two steps, since
/// they're genuinely different pieces of information: WHO the admin is
/// (identity -- device_id + public key, stable, from TrustedDeviceStore,
/// set once at pairing time) versus WHERE they currently are (a LAN
/// address, which changes across DHCP renewals/reconnects and is only
/// known from live discovery broadcasts, never persisted). Pairing
/// (sync_pair_with_scanned_qr) is what populates the first; this
/// function is what makes that actually save the person from re-typing
/// an IP address on every single propose call afterward -- previously
/// every sync_propose_* call required a manually-typed admin_address
/// regardless of whether this device had ever paired with anyone.
///
/// Shares its core lookup with the existing sync_resolve_admin_address
/// command rather than duplicating it -- both need "which discovered
/// device matches my trusted admin's device_id," and that command
/// already gets the address construction right (IP from the discovery
/// broadcast's SocketAddr, port from the SEPARATE tcp_port field --
/// d.address alone carries the UDP packet's ephemeral source port, not
/// the TCP listener port anything here needs to actually connect to;
/// see sync_discovered_devices's own comment on the same distinction,
/// caught the same way this was).
fn resolve_admin_address(st: &AppState) -> Result<std::net::SocketAddr, String> {
    let data_dir = st.vault_path.parent().ok_or("No data directory")?;
    let admin = sync::device_identity::TrustedDeviceStore::current_admin(data_dir)
 .ok_or("Not paired with an admin device yet -- scan its QR code first, or enter its address manually")?;

    let sync_state = st.sync_state.clone().ok_or("Sync not started")?;
    let ss = sync_state.lock().map_err(|_| "sync state poisoned")?;
    ss.discovered_devices()
 .into_iter()
 .find(|d| d.device_id == admin.device_id)
 .map(|d| std::net::SocketAddr::new(d.address.ip(), d.tcp_port))
 .ok_or_else(|| format!(
 "Paired admin device \"{}\" isn't currently visible on this network -- make sure it's running and sync is started there too",
 admin.display_name
 ))
}

/// explicit that only the core fields propagate.
#[tauri::command]
fn sync_propose_create(
    entry_id: String,
    admin_address: Option<String>,
    state: State<SharedState>,
) -> Result<(), String> {
    let mut st = state.lock().unwrap();

    // Fetched first, deliberately, before any vault()-derived borrow
    // exists -- avoids any question of whether that borrow's lifetime
    // has ended by the time sync_state is touched.
    let sync_state = st.sync_state.clone().ok_or("Sync not started")?;
    let device_id = sync_state
        .lock()
        .map_err(|_| "sync state poisoned")?
        .identity
        .device_id
        .clone();

    let entry_tier = st
        .vault()?
        .get_entry(&entry_id)
        .ok_or("Entry not found")?
        .tier;
    let tier_key = st.tier_key(entry_tier)?;
    let tier_crypto = VaultCrypto::new(tier_key);

    let payload = {
        let vault = st.vault()?;
        let entry = vault.get_entry(&entry_id).ok_or("Entry not found")?;
        sync::apply::SyncEntryPayload::from_entry(entry, &tier_crypto, None) // nothing to conflict with yet for a Create
            .map_err(|e| e.to_string())?
    };

    let addr: std::net::SocketAddr = match admin_address {
        Some(a) => a.parse().map_err(|_| "Invalid address".to_string())?,
        None => resolve_admin_address(&st)?,
    };
    drop(st); // release the AppState lock before the blocking network push below

    let payload_json = serde_json::to_vec(&payload).map_err(|e| e.to_string())?;
    let item = sync::queue_item::QueueItem::new_create_or_update(
        &device_id,
        sync::queue_item::QueueOperation::Create,
        entry_tier,
        &entry_id,
        &tier_crypto,
        &payload_json,
    )
    .map_err(|e| e.to_string())?;

    sync::service::push_queue_item(addr, &item).map_err(|e| e.to_string())
}

/// Propose sharing a LOCAL edit with paired devices via sync. Same
/// separation-of-concerns as sync_propose_create: this device's own copy
/// already has the edit applied the normal way (the caller must have
/// already called `update_entry`) -- this command's only job is
/// snapshotting the entry's CURRENT state (of the same safe field
/// subset Create carries -- see SyncEntryPayload) and pushing it as an
/// Update for the admin to approve.
///
/// Deliberately a WHOLESALE snapshot, not a diff of what update_entry
/// actually changed -- every safe field gets sent, whether this specific
/// edit touched it or not. This is what lets the receiving side apply it
/// with plain field assignment (see sync/apply.rs's apply_update_fields)
/// instead of needing update_entry's real tri-state partial-update
/// semantics replicated over the wire -- see that module's doc comment
/// for the full reasoning.
///
/// base_updated_at is set to this entry's CURRENT updated_at (i.e.
/// already reflecting the local edit that just happened, not some
/// earlier "before this edit" value) -- it's the baseline the RECEIVING
/// device will compare ITS OWN copy against at apply time, not a record
/// of what this device's state used to be.
#[tauri::command]
fn sync_propose_update(
    entry_id: String,
    admin_address: Option<String>,
    state: State<SharedState>,
) -> Result<(), String> {
    let mut st = state.lock().unwrap();

    let sync_state = st.sync_state.clone().ok_or("Sync not started")?;
    let device_id = sync_state
        .lock()
        .map_err(|_| "sync state poisoned")?
        .identity
        .device_id
        .clone();

    let entry_tier = st
        .vault()?
        .get_entry(&entry_id)
        .ok_or("Entry not found")?
        .tier;
    let tier_key = st.tier_key(entry_tier)?;
    let tier_crypto = VaultCrypto::new(tier_key);

    let payload = {
        let vault = st.vault()?;
        let entry = vault.get_entry(&entry_id).ok_or("Entry not found")?;
        sync::apply::SyncEntryPayload::from_entry(entry, &tier_crypto, Some(entry.updated_at))
            .map_err(|e| e.to_string())?
    };

    let addr: std::net::SocketAddr = match admin_address {
        Some(a) => a.parse().map_err(|_| "Invalid address".to_string())?,
        None => resolve_admin_address(&st)?,
    };
    drop(st); // release the AppState lock before the blocking network push below

    let payload_json = serde_json::to_vec(&payload).map_err(|e| e.to_string())?;
    let item = sync::queue_item::QueueItem::new_create_or_update(
        &device_id,
        sync::queue_item::QueueOperation::Update,
        entry_tier,
        &entry_id,
        &tier_crypto,
        &payload_json,
    )
    .map_err(|e| e.to_string())?;

    sync::service::push_queue_item(addr, &item).map_err(|e| e.to_string())
}

/// One flagged sync-Update conflict, ready for a human to review: both
/// sides' values for the same safe field subset, so they can compare and
/// pick one. `local` is None if the entry no longer exists on this
/// device at all (deleted since the conflict was recorded) -- see
/// resolve_sync_conflict's doc comment for what that means for
/// resolution.
#[derive(Serialize)]
struct SyncConflictSummary {
    item_id: String,
    entry_id: String,
    local: Option<sync::apply::SyncEntryPayload>,
    incoming: sync::apply::SyncEntryPayload,
}

/// Lists every recorded sync conflict this device currently has
/// decrypted values for. A conflict whose tier isn't currently
/// accessible (vault locked entirely, or that specific tier PIN-gated/
/// time-windowed/travel-hidden) is silently skipped from the list rather
/// than erroring the whole call out -- same "just don't show what you
/// can't currently unlock" treatment the rest of the app already gives
/// tier-gated content elsewhere. Call again after unlocking further to
/// see more.
#[tauri::command]
fn list_sync_conflicts(state: State<SharedState>) -> Result<Vec<SyncConflictSummary>, String> {
    let mut st = state.lock().unwrap();
    st.ensure_sync_conflicts_loaded();

    // Work from a cloned snapshot of the conflict list, not a live
    // reference into st.sync_conflicts -- the loop body below needs
    // st.tier_key()/st.vault() calls, which would otherwise overlap with
    // an active borrow of st.sync_conflicts itself.
    let conflicts = st.sync_conflicts.clone();
    let mut out = Vec::new();

    for item in conflicts {
        let tier_key = match st.tier_key(item.tier) {
            Ok(k) => k,
            Err(_) => continue, // not accessible right now -- skip, don't error the whole list
        };
        let tier_crypto = VaultCrypto::new(tier_key);

        let incoming = match sync::apply::decode_entry_payload(&item, &tier_crypto) {
            Ok(p) => p,
            Err(_) => continue, // malformed/undecryptable -- nothing useful to show for this one
        };

        let local = st
            .vault()
            .ok()
            .and_then(|v| v.get_entry(&item.entry_id))
            .and_then(|entry| {
                sync::apply::SyncEntryPayload::from_entry(
                    entry,
                    &tier_crypto,
                    Some(entry.updated_at),
                )
                .ok()
            });

        out.push(SyncConflictSummary {
            item_id: item.id.clone(),
            entry_id: item.entry_id.clone(),
            local,
            incoming,
        });
    }

    Ok(out)
}

/// Resolves a previously-flagged sync conflict (see sync/apply.rs's
/// ApplyResult::Conflict and AppState.queue_sync_conflict) once a human
/// has reviewed both sides via list_sync_conflicts and picked one.
///
/// - keep_incoming = true: applies the incoming update's fields
/// unconditionally (force_apply_update), bypassing the conflict
/// check that flagged it in the first place -- the human's choice
/// IS the resolution of that check. Fails if the local entry no
/// longer exists at all (deleted since the conflict was recorded) --
/// deliberately NOT treated as "re-create the entry from the stale
/// update," since resurrecting an intentionally-deleted entry from
/// an unrelated edit isn't really "keeping the incoming version" in
/// any meaningful sense. In that specific case, keep_incoming=false
/// (just discard the conflict record) is the only real option.
/// - keep_incoming = false: the local version wins by doing nothing to
/// the entry -- just removes the conflict record so it stops being
/// flagged.
///
/// Either way, the conflict is removed from st.sync_conflicts (and its
/// disk mirror) once resolved -- it's not still "pending" after a human
/// has made the call.
#[tauri::command]
fn resolve_sync_conflict(
    item_id: String,
    keep_incoming: bool,
    state: State<SharedState>,
) -> Result<(), String> {
    let mut st = state.lock().unwrap();
    st.ensure_sync_conflicts_loaded();

    let idx = st
        .sync_conflicts
        .iter()
        .position(|q| q.id == item_id)
        .ok_or("Conflict not found")?;
    let item = st.sync_conflicts.remove(idx);
    st.persist_sync_conflicts();

    if keep_incoming {
        let tier_key = st.tier_key(item.tier)?;
        let tier_crypto = VaultCrypto::new(tier_key);
        let vault = st.vault_mut()?;
        sync::apply::force_apply_update(&item, &tier_crypto, vault).map_err(|e| e.to_string())?;
        st.save()?;
    }
    // keep_incoming == false: local wins by construction -- nothing more
    // to do once the conflict record above is gone.

    Ok(())
}

/// separation-of-concerns as sync_propose_create: this device deletes
/// its own copy the normal way (delete_entry); this command's only job
/// is telling the admin about it so other devices' copies eventually
/// catch up too.
#[tauri::command]
fn sync_propose_delete(
    entry_id: String,
    entry_tier: Tier,
    admin_address: Option<String>,
    state: State<SharedState>,
) -> Result<(), String> {
    let st = state.lock().unwrap();
    let sync_state = st.sync_state.clone().ok_or("Sync not started")?;
    let device_id = sync_state
        .lock()
        .map_err(|_| "sync state poisoned")?
        .identity
        .device_id
        .clone();

    let addr: std::net::SocketAddr = match admin_address {
        Some(a) => a.parse().map_err(|_| "Invalid address".to_string())?,
        None => resolve_admin_address(&st)?,
    };
    drop(st);

    let item = sync::queue_item::QueueItem::new_delete(&device_id, entry_tier, &entry_id);
    sync::service::push_queue_item(addr, &item).map_err(|e| e.to_string())
}

// ── main ───────────────────────────────────────────────────────────────────────

fn main() {
    let data_dir = dirs::data_local_dir()
        .unwrap_or_else(|| PathBuf::from("."))
        .join("Mithrad");

    let vault_path = data_dir.join("vault.pvx");
    let config_path = data_dir.join("config.json");

    let _ = fs::create_dir_all(&data_dir);

    // The breach database feature was removed: delete any database or
    // partial download it left behind so no dead weight sits on disk.
    let _ = fs::remove_file(data_dir.join("hibp_prefixes.db"));
    if let Ok(rd) = fs::read_dir(&data_dir) {
        for e in rd.flatten() {
            let name = e.file_name().to_string_lossy().to_string();
            if name.starts_with("hibp_prefixes.db.downloading") {
                let _ = fs::remove_file(e.path());
            }
        }
    }

    let config_on_disk = AppConfig::load(&config_path);

    // Self-heal the Windows Run key: if auto-start is enabled but the stored
    // command points at an old build location (app moved / rebuilt elsewhere),
    // re-register THIS exe before the UI ever loads. See the function's doc
    // comment, without this, a moved install stops launching at login while
    // Settings still reports auto-start as on.
    ensure_auto_start_registry(config_on_disk.auto_start);
    let initial_always_on_top = config_on_disk.always_on_top;
    let initial_window_width = config_on_disk.window_width;
    let initial_window_height = config_on_disk.window_height;
    let initial_start_minimized = config_on_disk.start_minimized;
    let initial_zoom = config_on_disk.zoom;
    let state = Mutex::new(AppState::new(vault_path, config_path));

    tauri::Builder::default()
        .manage(state)
        .menu(build_menu())
        .system_tray(build_tray())
        .setup(move |app| {
            if let Some(window) = app.get_window("main") {
                // Apply persisted "always on top" preference.
                if initial_always_on_top {
                    let _ = window.set_always_on_top(true);
                }
                // Apply persisted window size.
                let _ = window.set_size(Size::Logical(LogicalSize {
                    width: initial_window_width,
                    height: initial_window_height,
                }));
                // Apply zoom via CSS inject.
                if (initial_zoom - 1.0).abs() > 0.01 {
                    let _ = window.eval(&format!(
                        "document.documentElement.style.zoom = '{}'",
                        initial_zoom
                    ));
                }
            }
            // Start minimized to tray (hide window right after showing).
            if initial_start_minimized {
                if let Some(window) = app.get_window("main") {
                    let _ = window.hide();
                }
            }
            // Enforce the idle timeout even when no command arrives: lock the
            // vault and tell the UI, instead of leaving a decrypted session
            // behind a screen that silently stops working.
            let auto_lock_app = app.handle();
            std::thread::spawn(move || auto_lock_monitor(auto_lock_app));
            Ok(())
        })
        .on_window_event(|event| {
            if let WindowEvent::CloseRequested { api, .. } = event.event() {
                let app = event.window().app_handle();
                let state: State<SharedState> = app.state();
                let close_to_tray = state.lock().unwrap().config.close_to_tray;
                if close_to_tray {
                    api.prevent_close();
                    hide_window_and_maybe_lock(&app, &state);
                }
                // If close_to_tray is false, the window closes normally.
                // Tauri exits the app once the last window closes.
            }
        })
        .on_system_tray_event(|app, event| {
            if let SystemTrayEvent::MenuItemClick { ref id, .. } = event {
                let state: State<SharedState> = app.state();
                match id.as_str() {
                    "show" => {
                        if let Some(window) = app.get_window("main") {
                            let _ = window.show();
                            let _ = window.set_focus();
                        }
                    }
                    "lock" => {
                        let _ = lock_vault(state);
                        let _ = app.emit_all("vault-locked", ());
                    }
                    "panic" => {
                        let _ = global_panic(state);
                        let _ = app.emit_all("vault-locked", ());
                        if let Some(window) = app.get_window("main") {
                            let _ = window.show();
                            let _ = window.set_focus();
                        }
                    }
                    "quit" => {
                        app.exit(0);
                    }
                    _ => {}
                }
            }
            if let SystemTrayEvent::LeftClick { .. } = event {
                if let Some(window) = app.get_window("main") {
                    let _ = window.show();
                    let _ = window.set_focus();
                }
            }
        })
        .on_menu_event(|event| {
            let app = event.window().app_handle();
            let state: State<SharedState> = app.state();
            let id = event.menu_item_id();

            match id {
                // ── Window-chrome actions: handled entirely in Rust ────────
                "minimize" => {
                    if let Some(window) = app.get_window("main") {
                        let _ = window.minimize();
                    }
                }
                "hide_to_tray" | "close_window" => {
                    hide_window_and_maybe_lock(&app, &state);
                }
                "always_on_top" => {
                    let _ = toggle_always_on_top(app.clone(), state);
                }
                "toggle_fullscreen" => {
                    let _ = toggle_fullscreen(app.clone());
                }

                // ── Vault actions ───────────────────────────────────────────
                "lock" => {
                    state.lock().unwrap().lock_now();
                    let _ = app.emit_all("vault-locked", ());
                }
                "quit" => {
                    app.exit(0);
                }

                "help_github" => {
                    let _ = open_url("https://github.com/mh3nj/Mithrad".to_string());
                }
                "help_issue" => {
                    let _ = open_url("https://github.com/mh3nj/Mithrad/issues".to_string());
                }
                "help_follow" => {
                    let _ = open_url("https://github.com/mh3nj".to_string());
                }
                "check_updates" => {
                    let _ = open_url("https://github.com/mh3nj/Mithrad/releases".to_string());
                }
                // Placeholder until the Mithrad WebVault companion site is live.
                // Points to the GitHub repo for now so the menu item is never a dead click.
                "go_to_webvault" => {
                    let _ = open_url("https://github.com/mh3nj/Mithrad".to_string());
                }

                // ── Everything else: forward to the frontend ────────────────
                // (new_entry, save, import_export, focus_search, open_generator,
                // zoom_*, cycle_theme, reload, copy_username/password/totp,
                // open_settings, open_change_password, open_security_report,
                // open_about)
                other => {
                    let _ = app.emit_all("menu", other);
                }
            }
        })
        .invoke_handler(tauri::generate_handler![
            vault_exists,
            license_status,
            activate_license,
            create_vault,
            unlock_vault,
            verify_auth_step,
            lock_vault,
            change_master_password,
            list_auth_steps,
            add_password_step,
            add_pattern_step,
            add_security_question_step,
            remove_auth_step,
            setup_emergency_access,
            clear_emergency_access,
            configure_duress_suffix,
            clear_duress_suffix,
            duress_suffix_configured,
            gesture_status,
            configure_gesture,
            clear_gesture,
            emergency_access_status,
            recover_vault_with_shares,
            get_backup_schedule,
            set_backup_schedule,
            run_backup_now,
            check_and_run_scheduled_backup,
            list_backup_files,
            restore_from_backup_file,
            get_access_policy,
            set_tier_time_window,
            set_tier_pin,
            verify_tier_pin,
            set_travel_mode,
            clear_travel_mode,
            tier_access_status,
            list_vaults,
            current_vault_meta,
            create_named_vault,
            switch_vault,
            rename_vault,
            delete_vault,
            sync_start,
            sync_device_id,
            sync_discovered_devices,
            sync_resolve_admin_address,
            sync_is_admin_on_this_device,
            sync_generate_admin_identity,
            sync_create_pairing_offer,
            sync_pair_with_scanned_qr,
            sync_pending_queue,
            sync_reject_queue_item,
            sync_approve_queue_item,
            sync_propose_create,
            sync_propose_update,
            sync_propose_delete,
            list_sync_conflicts,
            resolve_sync_conflict,
            list_entries,
            get_custom_fields,
            add_entry,
            get_password,
            copy_password,
            copy_username,
            copy_text,
            delete_entry,
            toggle_favorite,
            toggle_pinned,
            set_password,
            update_entry,
            set_icon,
            move_entry_tier,
            wipe_tier,
            global_panic,
            factory_reset,
            feed_chaos,
            generate_password,
            generate_diceware,
            password_entropy,
            get_totp,
            copy_totp,
            security_report,
            suggest_strong_password,
            lock_status,
            vault_fingerprint_phrase,
            set_auto_lock_timeout,
            record_activity,
            get_app_config,
            set_app_config,
            open_url,
            hide_to_tray,
            toggle_always_on_top,
            set_always_on_top,
            toggle_fullscreen,
            set_window_size,
            set_auto_start,
            set_tray_icon,
            list_trash,
            restore_from_trash,
            delete_forever,
            empty_trash,
            trash_count,
            list_entry_history,
            clear_entry_history,
            list_attachments,
            get_attachment_data,
            add_attachment,
            delete_attachment,
            import_entries,
            export_entries,
        ])
        .run(tauri::generate_context!())
        .expect("error running Mithrad");
}
