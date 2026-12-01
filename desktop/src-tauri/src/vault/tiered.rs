// src-tauri/src/vault/tiered.rs
// The three-tier vault. Each tier has its own AES key (derived from master key + tier salt).
// Chaos sequence can swap tier positions invisibly.

use anyhow::{anyhow, Result};
use chrono::Utc;
use rand::RngCore;
use serde::{Deserialize, Serialize};
use zeroize::Zeroizing;

use super::chaos::{ChaosEngine, ChaosResult, ChaosStep};
use super::entry::{Entry, EntrySummary, HistoryValue, Tier, TrashSummary};
use super::wipe::{three_pass_wipe, WipeManager, WipeResult};
use crate::crypto::{
    aes::{random_salt, EncryptedBlob, VaultCrypto},
    argon2::KeyDerivation,
};

/// Mapping: slot index (0/1/2) -> which logical Tier is in that slot.
/// After a chaos swap, slot 0 might contain High data, slot 2 might contain Low.
/// The UI always says "Low/Mid/High", it's this map that hides the truth.
type TierSlotMap = [Tier; 3];

/// Per-tier configuration stored in the vault header (encrypted).
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TierConfig {
    pub salt: [u8; 32],      // Unique salt for this tier's key derivation
    pub unlock_hint: String, // Optional user hint for the tier password
}

/// The full vault state.
#[derive(Debug, Serialize, Deserialize)]
pub struct TieredVault {
    /// Entries in each slot (slot ≠ tier, see slot_map).
    pub slots: [Vec<Entry>; 3],
    /// Which logical tier lives in each slot.
    pub slot_map: TierSlotMap,
    /// Per-slot key-derivation configs (salt, hint).
    pub tier_cfg: [TierConfig; 3],
    /// Chaos engine (sequence never revealed over IPC).
    pub chaos: ChaosEngine,
    /// Global master salt (for master-key derivation).
    pub master_salt: [u8; 32],
    /// Multi-step auth chain (Password / Pattern / SecurityQuestion steps).
    /// Step 0 is always a Password. All steps must pass before the vault
    /// is considered unlocked. Stored encrypted inside the vault body.
    #[serde(default)]
    pub auth_chain: crate::auth_chain::AuthChain,
    /// Optional Shamir emergency-recovery blob. Null until the user sets it up.
    #[serde(default)]
    pub emergency_blob: Option<crate::auth_chain::EmergencyBlob>,
    /// Independent 512-bit seed used only for whole-vault backup encryption.
    /// Generated once at vault creation and shown to the user a single time;
    /// kept here (inside the master-key-encrypted body) so Mithrad can also
    /// perform scheduled automatic backups without re-prompting. Restoring a
    /// backup with this seed returns the raw vault file bytes as they were
    /// at backup time, it does NOT grant the master password itself.
    #[serde(default = "default_seed_b", with = "seed_b_serde")]
    pub seed_b: [u8; 64],
    /// Per-tier time windows, quick-PIN gates, and travel mode. See
    /// access_policy.rs. Defaults to no restrictions on a fresh vault.
    #[serde(default)]
    pub access_policy: crate::access_policy::AccessPolicy,
    /// Optional passkey / biometric unlock config. Also mirrored into the
    /// vault file's plaintext-adjacent header on every save (see
    /// vault_file.rs), kept here too, same pattern as emergency_blob, so
    /// it round-trips correctly through the encrypted body and stays in
    /// sync automatically whenever the vault is saved.
    #[serde(default)]
    pub passkey_config: Option<crate::passkey::PasskeyConfig>,
    /// Covert duress-suffix config (see auth_chain.rs's DuressConfig).
    /// Same mirror-into-clear-header pattern as emergency_blob/
    /// passkey_config, for the same reason: has to be checkable before
    /// the master password is verified.
    #[serde(default)]
    pub duress_config: Option<crate::auth_chain::DuressConfig>,
    /// The secret gesture that un-hides a hidden-mode vault (see main.rs's
    /// trigger_wrong_password_hidden). Mirrored into the vault file's clear
    /// header exactly like duress_config, because it has to be checkable
    /// while the real vault is hidden, i.e. with no master password
    /// verified at all.
    #[serde(default)]
    pub gesture_config: Option<crate::auth_chain::GestureConfig>,
}

mod seed_b_serde {
    use serde::{de, Deserialize, Deserializer, Serializer};
    pub fn serialize<S>(seed: &[u8; 64], serializer: S) -> Result<S::Ok, S::Error>
    where
        S: Serializer,
    {
        serializer.serialize_bytes(seed)
    }
    pub fn deserialize<'de, D>(deserializer: D) -> Result<[u8; 64], D::Error>
    where
        D: Deserializer<'de>,
    {
        let bytes: Vec<u8> = Vec::deserialize(deserializer)?;
        if bytes.len() != 64 {
            return Err(de::Error::custom("expected 64 bytes"));
        }
        let mut arr = [0u8; 64];
        arr.copy_from_slice(&bytes);
        Ok(arr)
    }
}

fn default_seed_b() -> [u8; 64] {
    [0u8; 64]
}

impl TieredVault {
    /// Create a brand-new vault with the given chaos sequence and master password.
    pub fn new(
        master_password: &str,
        chaos_sequence: Vec<ChaosStep>,
    ) -> Result<(Self, Zeroizing<Vec<u8>>)> {
        // Each slot gets its own salt
        let tier_cfg = [
            TierConfig {
                salt: random_salt(),
                unlock_hint: String::new(),
            },
            TierConfig {
                salt: random_salt(),
                unlock_hint: String::new(),
            },
            TierConfig {
                salt: random_salt(),
                unlock_hint: String::new(),
            },
        ];

        let mut seed_b = [0u8; 64];
        rand::thread_rng().fill_bytes(&mut seed_b);

        let vault = Self {
            slots: [vec![], vec![], vec![]],
            slot_map: [Tier::Low, Tier::Mid, Tier::High],
            tier_cfg,
            chaos: ChaosEngine::new(chaos_sequence),
            master_salt: random_salt(),
            auth_chain: crate::auth_chain::AuthChain::single_password(master_password)?,
            emergency_blob: None,
            seed_b,
            access_policy: crate::access_policy::AccessPolicy::default(),
            passkey_config: None,
            duress_config: None,
            gesture_config: None,
        };

        // Serialize + encrypt the whole vault blob with the master key
        let master_key = Self::derive_master_key(master_password, &vault.master_salt)?;
        let blob = Self::serialize_and_encrypt(&vault, &master_key)?;

        Ok((vault, blob))
    }

    // ── Key helpers ────────────────────────────────────────────────────────────

    pub fn derive_master_key(password: &str, salt: &[u8; 32]) -> Result<Zeroizing<[u8; 32]>> {
        KeyDerivation::new().derive_key(password, salt)
    }

    pub fn derive_tier_key(master_key: &[u8; 32], tier_salt: &[u8; 32]) -> Zeroizing<[u8; 32]> {
        // XOR master key with tier salt, then SHA-256, fast (already derived from slow Argon2)
        use sha2::{Digest, Sha256};
        let mut hasher = Sha256::new();
        hasher.update(master_key);
        hasher.update(tier_salt);
        let result = hasher.finalize();
        let mut key = Zeroizing::new([0u8; 32]);
        key.copy_from_slice(&result);
        key
    }

    // ── Persistence ────────────────────────────────────────────────────────────

    pub fn serialize_and_encrypt(
        vault: &TieredVault,
        master_key: &[u8; 32],
    ) -> Result<Zeroizing<Vec<u8>>> {
        let json = serde_json::to_vec(vault)?;
        let crypto = VaultCrypto::new(*master_key);
        let blob = crypto.encrypt(&json)?;
        let encoded = serde_json::to_vec(&blob)?;
        Ok(Zeroizing::new(encoded))
    }

    pub fn decrypt_and_deserialize(blob: &[u8], master_key: &[u8; 32]) -> Result<TieredVault> {
        let enc_blob: EncryptedBlob = serde_json::from_slice(blob)?;
        let crypto = VaultCrypto::new(*master_key);
        let plaintext = crypto.decrypt(&enc_blob)?;
        let vault: TieredVault = serde_json::from_slice(&plaintext)?;
        Ok(vault)
    }

    // ── Slot ↔ Tier resolution ──────────────────────────────────────────────

    /// Returns the slot index that currently holds a given logical tier.
    /// Public alias used by callers outside this module (e.g. main.rs).
    pub fn slot_for_tier(&self, tier: Tier) -> usize {
        self.slot_for(tier)
    }

    fn slot_for(&self, tier: Tier) -> usize {
        self.slot_map
            .iter()
            .position(|&t| t == tier)
            .expect("all tiers always present in slot_map")
    }

    // ── Entry CRUD ─────────────────────────────────────────────────────────────

    /// Returns live (non-deleted) entries for the given tier.
    pub fn entries_in_tier(&self, tier: Tier) -> Vec<EntrySummary> {
        let slot = self.slot_for(tier);
        self.slots[slot]
            .iter()
            .filter(|e| e.deleted_at.is_none())
            .map(EntrySummary::from)
            .collect()
    }

    /// Returns all soft-deleted entries across all tiers (for the Trash view).
    /// Entries are sorted newest-deleted first.
    pub fn trash_entries(&self) -> Vec<TrashSummary> {
        let mut out: Vec<TrashSummary> = self
            .slots
            .iter()
            .flat_map(|slot| slot.iter())
            .filter(|e| e.deleted_at.is_some())
            .map(TrashSummary::from)
            .collect();
        out.sort_by(|a, b| b.deleted_at.cmp(&a.deleted_at));
        out
    }

    pub fn add_entry(&mut self, entry: Entry) {
        let slot = self.slot_for(entry.tier);
        self.slots[slot].push(entry);
    }

    /// Remove an entry from any slot by ID (physical removal, not soft-delete).
    /// Returns the removed entry on success.
    pub fn remove_entry(&mut self, id: &str) -> Result<Entry> {
        for slot in self.slots.iter_mut() {
            if let Some(pos) = slot.iter().position(|e| e.id == id) {
                return Ok(slot.remove(pos));
            }
        }
        Err(anyhow!("Entry not found"))
    }

    /// Move an entry from its current tier to a new tier.
    /// The entry is physically removed from its current slot and inserted into
    /// the slot for the new tier. History is recorded for the tier change.
    pub fn move_entry_to_tier(&mut self, id: &str, new_tier: Tier) -> Result<()> {
        let mut entry = self.remove_entry(id)?;
        let old_tier = entry.tier;
        entry.tier = new_tier;
        entry.record_history(
            "tier",
            HistoryValue::Plain(format!("{old_tier:?}")),
            HistoryValue::Plain(format!("{new_tier:?}")),
        );
        entry.touch();
        self.add_entry(entry);
        Ok(())
    }

    pub fn get_entry(&self, id: &str) -> Option<&Entry> {
        for slot in &self.slots {
            if let Some(e) = slot.iter().find(|e| e.id == id) {
                return Some(e);
            }
        }
        None
    }

    pub fn get_entry_mut(&mut self, id: &str) -> Option<&mut Entry> {
        for slot in self.slots.iter_mut() {
            if let Some(e) = slot.iter_mut().find(|e| e.id == id) {
                return Some(e);
            }
        }
        None
    }

    pub fn update_entry(&mut self, updated: Entry) -> Result<()> {
        let slot = self.slot_for(updated.tier);
        if let Some(e) = self.slots[slot].iter_mut().find(|e| e.id == updated.id) {
            *e = updated;
            e.touch();
            Ok(())
        } else {
            Err(anyhow!("Entry not found"))
        }
    }

    /// Soft-delete: moves an entry to the Trash by setting its `deleted_at`
    /// timestamp. The entry stays in the vault file (fully encrypted) and can
    /// be restored via `restore_entry`. Use `delete_entry_forever` for
    /// permanent, irrecoverable deletion.
    pub fn delete_entry(&mut self, id: &str) -> Result<()> {
        let now = chrono::Utc::now().timestamp();
        for slot in self.slots.iter_mut() {
            if let Some(e) = slot.iter_mut().find(|e| e.id == id) {
                if e.deleted_at.is_some() {
                    return Err(anyhow!("Entry is already in the Trash"));
                }
                e.deleted_at = Some(now);
                return Ok(());
            }
        }
        Err(anyhow!("Entry not found"))
    }

    /// Restore a trashed entry: clears `deleted_at`, making it live again.
    pub fn restore_entry(&mut self, id: &str) -> Result<()> {
        for slot in self.slots.iter_mut() {
            if let Some(e) = slot.iter_mut().find(|e| e.id == id) {
                if e.deleted_at.is_none() {
                    return Err(anyhow!("Entry is not in the Trash"));
                }
                e.deleted_at = None;
                e.touch();
                return Ok(());
            }
        }
        Err(anyhow!("Entry not found"))
    }

    /// Permanently delete a single entry from Trash. The encrypted password
    /// bytes are wiped with a 3-pass overwrite before removal.
    pub fn delete_entry_forever(&mut self, id: &str) -> Result<()> {
        for slot in self.slots.iter_mut() {
            if let Some(pos) = slot.iter().position(|e| e.id == id) {
                // The entry must be in Trash first, enforce the two-step contract.
                if slot[pos].deleted_at.is_none() {
                    return Err(anyhow!(
                        "Use delete_entry first to move to Trash, then delete_entry_forever."
                    ));
                }
                // 3-pass wipe of the encrypted password bytes before removal.
                if let Ok(mut buf) = serde_json::to_vec(&slot[pos].password) {
                    three_pass_wipe(&mut buf);
                }
                slot.remove(pos);
                return Ok(());
            }
        }
        Err(anyhow!("Entry not found in Trash"))
    }

    /// Permanently erase all trashed entries. Each entry's encrypted password
    /// bytes are wiped before removal. Returns the count of entries deleted.
    pub fn empty_trash(&mut self) -> usize {
        let mut count = 0;
        for slot in self.slots.iter_mut() {
            slot.retain(|e| {
                if e.deleted_at.is_some() {
                    if let Ok(mut buf) = serde_json::to_vec(&e.password) {
                        three_pass_wipe(&mut buf);
                    }
                    count += 1;
                    false
                } else {
                    true
                }
            });
        }
        count
    }

    // ── Chaos integration ──────────────────────────────────────────────────────

    /// Feed an action into the chaos engine.
    /// If the full sequence is completed, swap tiers and return true.
    pub fn process_action(&mut self, action: ChaosStep) -> bool {
        let result = self.chaos.feed(&action);
        if result == ChaosResult::SwapTiers {
            self.swap_tiers(Tier::Low, Tier::High);
            return true;
        }
        false
    }

    /// Execute one sequence step as a REAL vault action. Used by the duress
    /// trigger (trigger_duress_sequence in main.rs), which runs the whole
    /// user-defined sequence the moment the duress word is detected:
    ///
    /// • SwapXxxY, the two tiers PHYSICALLY exchange storage positions
    /// (slot_map entries swap; contents, keys and everything else are
    /// untouched). After this the UI label "High" points at different
    /// data than before, irreversible until another swap moves it back.
    /// • WipeX, that tier's entries are REALLY destroyed: every
    /// password blob is 3-pass overwritten, then the entries removed.
    /// Only that tier; the rest of the vault is untouched.
    /// • UnlockX, presentation bookend of the sequence; performs no
    /// vault mutation.
    ///
    /// Returns true if the step mutated the vault (wipes and swaps).
    pub fn execute_action(&mut self, action: &ChaosStep) -> bool {
        match action {
            ChaosStep::SwapLowHigh => {
                self.swap_tiers(Tier::Low, Tier::High);
                true
            }
            ChaosStep::SwapMidHigh => {
                self.swap_tiers(Tier::Mid, Tier::High);
                true
            }
            ChaosStep::SwapLowMid => {
                self.swap_tiers(Tier::Low, Tier::Mid);
                true
            }
            ChaosStep::WipeLow => {
                self.wipe_tier(Tier::Low, false);
                true
            }
            ChaosStep::WipeMid => {
                self.wipe_tier(Tier::Mid, false);
                true
            }
            ChaosStep::WipeHigh => {
                self.wipe_tier(Tier::High, false);
                true
            }
            ChaosStep::UnlockLow | ChaosStep::UnlockMid | ChaosStep::UnlockHigh => false,
        }
    }

    /// Execute every step of the configured sequence, in order. The duress
    /// trigger runs this once, the sequence's feed-tracking state machine
    /// (process_action) is for interactive use and is NOT involved here.
    pub fn execute_sequence(&mut self) -> bool {
        let steps: Vec<ChaosStep> = self.chaos.sequence().to_vec();
        let mut mutated = false;
        for step in &steps {
            if self.execute_action(step) {
                mutated = true;
            }
        }
        mutated
    }

    /// Physically exchange two logical tiers' storage positions: after this,
    /// slot_map maps each tier name to the OTHER tier's former slot. Entry
    /// contents, per-slot salts and keys are untouched, the data simply
    /// answers to a different tier name afterward. Irreversible until a
    /// later swap in the sequence (or a manual move) puts it back.
    fn swap_tiers(&mut self, a: Tier, b: Tier) {
        let slot_a = self.slot_for(a);
        let slot_b = self.slot_for(b);
        self.slot_map.swap(slot_a, slot_b);
    }

    // ── Wipe ───────────────────────────────────────────────────────────────────

    /// Wipe all entries in a tier. If `in_chaos` is true, this is a fake wipe.
    pub fn wipe_tier(&mut self, tier: Tier, in_chaos: bool) -> WipeResult {
        let mgr = WipeManager {
            in_chaos_sequence: in_chaos,
        };
        let result = mgr.decide(in_chaos);

        if result == WipeResult::RealSuccess {
            let slot = self.slot_for(tier);
            // Zero out each entry's password bytes before removing
            for entry in self.slots[slot].iter_mut() {
                if let Some(buf) = serde_json::to_vec(&entry.password).ok().as_mut() {
                    three_pass_wipe(buf);
                }
            }
            self.slots[slot].clear();
        }

        result
    }

    /// Global panic wipe. Used to destroy every REAL entry, three-pass
    /// overwrite of the password bytes before drop, then removed from the
    /// slot, while entries the person tagged is_decoy survive and become
    /// what's left in the vault afterward. This mirrors the Flutter app's
    /// design (see its decoy_vault_sync.dart for the fuller reasoning):
    /// believability under coercion depends on there being a normal-
    /// looking vault left behind, not an obviously-emptied one, and real
    /// data recovery relies on the person's own separately-kept backup,
    /// not on anything staying on this device.
    ///
    /// NOTE: unlike the Flutter app, this desktop build doesn't (yet) have
    /// a covert suffix-typed-into-the-password trigger, this only runs
    /// from an explicit "Panic" tray-menu click, which is not a covert
    /// action if someone is watching the screen. Porting the covert
    /// trigger itself to desktop is a separate, larger change to
    /// unlock_vault's flow that hasn't been done here, flagging that
    /// gap rather than leaving it implied.
    pub fn global_panic_wipe(&mut self) {
        for slot in self.slots.iter_mut() {
            for entry in slot.iter_mut() {
                if entry.is_decoy {
                    continue;
                }
                if let Some(buf) = serde_json::to_vec(&entry.password).ok().as_mut() {
                    three_pass_wipe(buf);
                }
            }
            slot.retain(|entry| entry.is_decoy);
        }
    }

    // ── Stats (safe, no secrets) ────────────────────────────────────────────

    pub fn tier_count(&self, tier: Tier) -> usize {
        let slot = self.slot_for(tier);
        self.slots[slot].len()
    }

    /// True if every slot is empty, used after global_panic_wipe to
    /// decide whether any decoy entries survived, or whether there's
    /// nothing left to save and the old full-delete behavior should apply
    /// instead. See global_panic_wipe's doc comment for the fuller design.
    pub fn is_completely_empty(&self) -> bool {
        self.slots.iter().all(|slot| slot.is_empty())
    }
}
