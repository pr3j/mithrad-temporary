// src-tauri/src/sync/apply.rs
//
// Applies an APPROVED queue item to this device's own vault. Callers
// must have already verified a QueueApproval for the exact item before
// calling anything here -- this module trusts that verification already
// happened, it doesn't re-check it.
//
// Create and Update carry the entry's full user-visible state: title,
// username, password, url, entry_kind, icon_url, folder_id, notes,
// tags, favorite, pinned, expiry_days, custom fields (hidden fields
// re-encrypted under the receiving tier key), TOTP, attachments and
// edit history. Conflict detection still uses base_updated_at.
//
// - Update: supported, as a WHOLESALE replacement of the fields Create
// carries -- not a partial/tri-state edit like the local update_entry
// command supports. The proposing device always snapshots the entry's
// CURRENT full state (see main.rs's sync_propose_update) and ships
// that, so applying it is just overwriting those fields. History is
// merged by record id instead of replaced, so edits made on both
// devices survive.
//
// Conflict detection: SyncEntryPayload carries base_updated_at, the
// target entry's updated_at as the PROPOSING device saw it when it
// snapshotted the change. If the RECEIVING device's own copy has a
// different updated_at at apply time, something else changed it
// independently since (a local edit, or an earlier sync this device
// already applied) -- rather than silently overwrite that, apply_
// update returns ApplyResult::Conflict (not an error) and does NOT
// touch the entry. The caller (main.rs) is responsible for keeping
// the item somewhere a human can review and explicitly pick a side
// -- see AppState.sync_conflicts / list_sync_conflicts /
// resolve_sync_conflict. force_apply_update exists specifically for
// that resolution path: applies the same fields, deliberately
// bypassing the check, once a human has already made the call.
//
// - Delete: supported in full. No field-level complexity at all --
// it's the same single call delete_entry (main.rs) makes.

use crate::crypto::aes::{EncryptedBlob, VaultCrypto};
use crate::sync::queue_item::{QueueItem, QueueOperation};
use crate::vault::entry::{
    Attachment, CustomField, CustomFieldType, Entry, EntryKind, HistoryRecord, Tier,
    TotpConfigData, TotpKind,
};
use crate::vault::tiered::TieredVault;
use anyhow::{anyhow, Result};
use serde::{Deserialize, Serialize};
use std::collections::HashSet;

#[derive(Debug, Serialize, Deserialize)]
pub struct SyncCustomField {
    #[serde(default)]
    pub id: String,
    pub label: String,
    pub kind: CustomFieldType,
    pub value: String,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct SyncTotp {
    pub secret: String,
    #[serde(default)]
    pub pin: Option<String>,
    pub kind: TotpKind,
    pub digits: u32,
    pub period: u64,
    pub algorithm: String,
    #[serde(default)]
    pub pin_required: bool,
}

/// Full entry state carried by a sync Create or Update. Serialize is used
/// by the propose side (main.rs's sync_propose_create/sync_propose_update)
/// to build the plaintext JSON that then gets encrypted under the tier
/// key; Deserialize by the apply side (this file) to read it back.
#[derive(Debug, Serialize, Deserialize)]
pub struct SyncEntryPayload {
    #[serde(default)]
    pub entry_kind: EntryKind,
    pub title: String,
    pub username: String,
    pub password: String,
    pub url: String,
    pub icon_url: Option<String>,
    pub folder_id: Option<String>,
    pub notes: Option<String>,
    #[serde(default)]
    pub tags: Vec<String>,
    #[serde(default)]
    pub favorite: bool,
    #[serde(default)]
    pub pinned: bool,
    #[serde(default)]
    pub custom_fields: Vec<SyncCustomField>,
    #[serde(default)]
    pub totp: Option<SyncTotp>,
    #[serde(default)]
    pub attachments: Vec<Attachment>,
    #[serde(default)]
    pub history: Vec<HistoryRecord>,
    #[serde(default)]
    pub created_at: Option<i64>,
    #[serde(default)]
    pub password_changed_at: Option<i64>,
    pub expiry_days: Option<u32>,
    /// Only meaningful for Update -- the target entry's `updated_at` as
    /// the proposing device saw it when this payload was built. `None`
    /// for a Create payload (nothing to conflict with yet), and treated
    /// as "skip the conflict check" if somehow absent on an Update
    /// payload (an old-format payload predating this field) rather than
    /// refusing to apply at all.
    #[serde(default)]
    pub base_updated_at: Option<i64>,
}

impl SyncEntryPayload {
    /// Builds a payload snapshotting `entry`'s CURRENT full field
    /// values -- shared by main.rs's sync_propose_create/sync_propose_
    /// update (building what to SEND) and list_sync_conflicts (building
    /// the "local" side of a conflict to DISPLAY, for comparison against
    /// the incoming payload already stored in the QueueItem). All three
    /// need the exact same field mapping; keeping it in one place means
    /// they can't drift apart from each other.
    pub fn from_entry(
        entry: &Entry,
        tier_crypto: &VaultCrypto,
        base_updated_at: Option<i64>,
    ) -> Result<Self> {
        let password = tier_crypto.decrypt_str(&entry.password)?;

        let custom_fields = entry
            .custom_fields
            .iter()
            .map(|field| -> Result<SyncCustomField> {
                let value = match field.kind {
                    CustomFieldType::Hidden => {
                        let blob: EncryptedBlob =
                            serde_json::from_value(field.value.clone()).map_err(|e| {
                                anyhow!(
                                    "hidden custom field {} is malformed: {}",
                                    field.id,
                                    e
                                )
                            })?;
                        tier_crypto.decrypt_str(&blob)?.to_string()
                    }
                    CustomFieldType::Boolean => {
                        field.value.as_bool().unwrap_or(false).to_string()
                    }
                    CustomFieldType::Text => {
                        field.value.as_str().unwrap_or("").to_string()
                    }
                };
                Ok(SyncCustomField {
                    id: field.id.clone(),
                    label: field.label.clone(),
                    kind: field.kind,
                    value,
                })
            })
            .collect::<Result<Vec<_>>>()?;

        let totp = match &entry.totp_secret {
            Some(blob) => {
                let stored = tier_crypto.decrypt_str(blob)?;
                let (secret, pin) = match stored.split_once('\u{0}') {
                    Some((s, p)) => (s.to_string(), Some(p.to_string())),
                    None => (stored.to_string(), None),
                };
                let cfg = entry.totp_config.clone().unwrap_or_default();
                Some(SyncTotp {
                    secret,
                    pin: pin.filter(|p| !p.is_empty()),
                    kind: cfg.kind,
                    digits: cfg.digits,
                    period: cfg.period,
                    algorithm: cfg.algorithm,
                    pin_required: cfg.pin_required,
                })
            }
            None => None,
        };

        Ok(SyncEntryPayload {
            entry_kind: entry.entry_kind,
            title: entry.title.clone(),
            username: entry.username.clone(),
            password: password.to_string(),
            url: entry.url.clone(),
            icon_url: entry.icon_url.clone(),
            folder_id: entry.folder_id.clone(),
            notes: entry.notes.clone(),
            tags: entry.tags.clone(),
            favorite: entry.favorite,
            pinned: entry.pinned,
            custom_fields,
            totp,
            attachments: entry.attachments.clone(),
            history: entry.history.clone(),
            created_at: Some(entry.created_at),
            password_changed_at: Some(entry.password_changed_at),
            expiry_days: entry.expiry_days,
            base_updated_at,
        })
    }
}

/// Re-encrypts incoming plaintext custom fields under the receiving
/// device's tier key. Hidden fields use the same EncryptedBlob JSON
/// representation add_entry/update_entry write locally.
fn encode_custom_fields(
    fields: &[SyncCustomField],
    crypto: &VaultCrypto,
) -> Result<Vec<CustomField>> {
    fields
        .iter()
        .map(|field| -> Result<CustomField> {
            let value = match field.kind {
                CustomFieldType::Hidden => {
                    let blob = crypto.encrypt_str(&field.value)?;
                    serde_json::to_value(blob)?
                }
                CustomFieldType::Boolean => {
                    serde_json::Value::Bool(field.value == "true")
                }
                CustomFieldType::Text => {
                    serde_json::Value::String(field.value.clone())
                }
            };
            Ok(CustomField {
                id: if field.id.is_empty() {
                    uuid::Uuid::new_v4().to_string()
                } else {
                    field.id.clone()
                },
                label: field.label.clone(),
                kind: field.kind,
                value,
            })
        })
        .collect()
}

/// Rebuilds an entry's TOTP secret and config from the wire payload,
/// re-encrypting the secret (and optional PIN, NUL-separated) under the
/// receiving device's tier key.
fn apply_sync_totp(
    entry: &mut Entry,
    totp: &Option<SyncTotp>,
    crypto: &VaultCrypto,
) -> Result<()> {
    match totp {
        Some(t) => {
            let mut payload = t.secret.clone();
            if let Some(pin) = &t.pin {
                payload = format!("{}\u{0}{}", payload, pin);
            }
            entry.totp_secret = Some(crypto.encrypt_str(&payload)?);
            entry.totp_config = Some(TotpConfigData {
                kind: t.kind,
                digits: t.digits,
                period: t.period,
                algorithm: t.algorithm.clone(),
                pin_required: t.pin_required,
            });
        }
        None => {
            entry.totp_secret = None;
            entry.totp_config = None;
        }
    }
    Ok(())
}

/// Merges incoming history into the local log by record id, so edits
/// made on both devices survive a wholesale field overwrite. Keeps the
/// newest 500 records.
fn merge_history(local: &mut Vec<HistoryRecord>, incoming: &[HistoryRecord]) {
    let mut known: HashSet<String> = local.iter().map(|r| r.id.clone()).collect();
    for record in incoming {
        if known.insert(record.id.clone()) {
            local.push(record.clone());
        }
    }
    local.sort_by_key(|r| r.timestamp);
    if local.len() > 500 {
        local.drain(0..local.len() - 500);
    }
}

/// Outcome of successfully processing an approved item -- distinct from
/// Err, which means something went genuinely wrong (malformed payload,
/// decrypt failure, target entry missing). Conflict is a valid, expected
/// outcome of a well-formed Update whose target moved since it was
/// proposed -- not an error, but also not applied; see the module doc
/// comment's "Update" section for the full reasoning and what a caller
/// needs to do with it.
pub enum ApplyResult {
    Applied,
    Conflict,
}

/// Applies `item` (already verified-approved by the caller) to `vault`.
/// `tier_crypto` must be derived from the SAME tier `item.tier` names --
/// callers are responsible for that; this function doesn't re-derive it,
/// since key derivation needs the master key this module never holds.
pub fn apply_approved_queue_item(
    item: &QueueItem,
    tier_crypto: &VaultCrypto,
    vault: &mut TieredVault,
) -> Result<ApplyResult> {
    match item.operation {
        QueueOperation::Create => {
            apply_create(item, tier_crypto, vault)?;
            Ok(ApplyResult::Applied)
        }
        QueueOperation::Delete => {
            apply_delete(item, vault)?;
            Ok(ApplyResult::Applied)
        }
        QueueOperation::Update => apply_update(item, tier_crypto, vault),
    }
}

fn apply_create(
    item: &QueueItem,
    tier_crypto: &VaultCrypto,
    vault: &mut TieredVault,
) -> Result<()> {
    let payload = decode_entry_payload(item, tier_crypto)?;

    let encrypted_pw = tier_crypto.encrypt_str(&payload.password)?;
    let mut entry = Entry::new(
        item.tier,
        payload.title,
        payload.username,
        encrypted_pw,
        payload.url,
    );

    // Use the entry_id the origin device pre-assigned when it proposed
    // this Create, not the fresh random id Entry::new() just generated
    // -- so the entry has the SAME id everywhere it's ever applied,
    // matching what the admin actually signed off on.
    entry.id = item.entry_id.clone();

    entry.entry_kind = payload.entry_kind;
    entry.icon_url = payload.icon_url;
    entry.folder_id = payload.folder_id;
    entry.notes = payload.notes;
    entry.tags = payload.tags;
    entry.favorite = payload.favorite;
    entry.pinned = payload.pinned;
    entry.expiry_days = payload.expiry_days;
    entry.custom_fields = encode_custom_fields(&payload.custom_fields, tier_crypto)?;
    apply_sync_totp(&mut entry, &payload.totp, tier_crypto)?;
    entry.attachments = payload.attachments;
    entry.history = payload.history;
    if let Some(ts) = payload.created_at {
        entry.created_at = ts;
    }
    if let Some(ts) = payload.password_changed_at {
        entry.password_changed_at = ts;
    }

    vault.add_entry(entry);
    Ok(())
}

fn apply_delete(item: &QueueItem, vault: &mut TieredVault) -> Result<()> {
    vault.delete_entry(&item.entry_id)
}

fn apply_update(
    item: &QueueItem,
    tier_crypto: &VaultCrypto,
    vault: &mut TieredVault,
) -> Result<ApplyResult> {
    let payload = decode_entry_payload(item, tier_crypto)?;
    let entry = vault.get_entry_mut(&item.entry_id).ok_or_else(|| {
        anyhow!(
            "Update item {} targets entry {} which doesn't exist on this device",
            item.id,
            item.entry_id
        )
    })?;

    if let Some(base) = payload.base_updated_at {
        if entry.updated_at != base {
            // Something else changed this entry's updated_at since the
            // proposing device took its snapshot -- a local edit here,
            // or an earlier sync this device already applied. Don't
            // guess which side should win; leave the entry untouched
            // and let the caller route this to sync_conflicts for a
            // human to resolve via resolve_sync_conflict.
            return Ok(ApplyResult::Conflict);
        }
    }

    apply_update_fields(entry, tier_crypto, &payload)
}

/// Applies `payload`'s fields to `entry` unconditionally -- no conflict
/// check. Shared by apply_update (once it's confirmed there's no
/// conflict) and force_apply_update (once a human has explicitly chosen
/// "keep incoming" for a previously-flagged conflict) so the two paths
/// can't silently diverge in what "apply" actually means.
fn apply_update_fields(
    entry: &mut Entry,
    tier_crypto: &VaultCrypto,
    payload: &SyncEntryPayload,
) -> Result<ApplyResult> {
    // Compare against the CURRENT password before overwriting anything,
    // so an update that didn't actually change the password (the
    // wholesale-replacement design always resends every field, changed
    // or not) doesn't spuriously reset the password-expiry clock the way
    // mark_password_changed() would. Only entries whose password genuinely
    // changed should pay that cost.
    let current_password = tier_crypto.decrypt_str(&entry.password)?;
    let password_changed = *current_password != payload.password;

    entry.entry_kind = payload.entry_kind;
    entry.title = payload.title.clone();
    entry.username = payload.username.clone();
    if password_changed {
        entry.password = tier_crypto.encrypt_str(&payload.password)?;
    }
    entry.url = payload.url.clone();
    entry.icon_url = payload.icon_url.clone();
    entry.folder_id = payload.folder_id.clone();
    entry.notes = payload.notes.clone();
    entry.tags = payload.tags.clone();
    entry.favorite = payload.favorite;
    entry.pinned = payload.pinned;
    entry.expiry_days = payload.expiry_days;
    entry.custom_fields = encode_custom_fields(&payload.custom_fields, tier_crypto)?;
    apply_sync_totp(entry, &payload.totp, tier_crypto)?;
    entry.attachments = payload.attachments.clone();
    merge_history(&mut entry.history, &payload.history);

    if password_changed {
        entry.mark_password_changed(); // bumps updated_at + password_changed_at
    } else {
        entry.touch(); // just bump updated_at, so the NEXT sync's conflict check has a fresh baseline
    }

    Ok(ApplyResult::Applied)
}

/// Applies an Update's fields unconditionally, bypassing the conflict
/// check entirely -- for when a human has already reviewed a flagged
/// conflict (main.rs's resolve_sync_conflict) and explicitly chosen to
/// keep the incoming version over whatever's currently on this device.
/// Deliberately public and separate from apply_update: the conflict-
/// resolution caller already knows it's overriding a real divergence
/// and has a human's explicit consent to do so, which is a different
/// situation from apply_update's normal "only proceed if nothing
/// changed underneath" contract.
pub fn force_apply_update(
    item: &QueueItem,
    tier_crypto: &VaultCrypto,
    vault: &mut TieredVault,
) -> Result<()> {
    let payload = decode_entry_payload(item, tier_crypto)?;
    let entry = vault.get_entry_mut(&item.entry_id).ok_or_else(|| {
        anyhow!(
            "Update item {} targets entry {} which no longer exists",
            item.id,
            item.entry_id
        )
    })?;
    apply_update_fields(entry, tier_crypto, &payload)?;
    Ok(())
}

/// Decrypts and parses a Create or Update item's payload into a
/// SyncEntryPayload. Shared by apply_create, apply_update, and
/// force_apply_update (the last of which needs to decode the SAME
/// payload again after a human decides to force-apply a flagged
/// conflict) so all three read the wire format identically. Public so
/// main.rs's list_sync_conflicts can decode a conflict's incoming
/// payload for display too, without duplicating this logic.
pub fn decode_entry_payload(
    item: &QueueItem,
    tier_crypto: &VaultCrypto,
) -> Result<SyncEntryPayload> {
    let plaintext = item
        .decrypt_payload(tier_crypto)?
        .ok_or_else(|| anyhow!("item {} has no payload", item.id))?;
    serde_json::from_slice(&plaintext).map_err(|e| anyhow!("malformed sync entry payload: {}", e))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::vault::chaos::ChaosStep;
    use zeroize::Zeroizing;

    fn test_crypto() -> VaultCrypto {
        VaultCrypto::from_zeroizing(Zeroizing::new([5u8; 32]))
    }

    /// A real, minimal vault via the same constructor the rest of the
    /// app uses -- no invented test-only scaffolding, no hand-built
    /// struct literal guessing at fields this module doesn't own.
    fn test_vault() -> TieredVault {
        let (vault, _encrypted_blob) =
            TieredVault::new("test-password", vec![ChaosStep::UnlockLow])
                .expect("TieredVault::new should succeed with a valid password and chaos sequence");
        vault
    }

    fn make_create_item(payload_json: &[u8]) -> QueueItem {
        QueueItem::new_create_or_update(
            "device-a",
            QueueOperation::Create,
            Tier::Mid,
            "entry-fixed-id",
            &test_crypto(),
            payload_json,
        )
        .unwrap()
    }

    #[test]
    fn apply_create_adds_entry_with_the_preassigned_id() {
        let payload = serde_json::json!({
        "title": "Example Site",
        "username": "alice",
        "password": "correct horse battery staple",
        "url": "https://example.com",
        "icon_url": null,
        "folder_id": null,
        "notes": "a note",
        "tags": ["work"],
        "favorite": true,
        "expiry_days": 90
        });
        let item = make_create_item(&serde_json::to_vec(&payload).unwrap());
        let crypto = test_crypto();
        let mut vault = test_vault();

        apply_approved_queue_item(&item, &crypto, &mut vault).unwrap();

        let entry = vault
            .get_entry("entry-fixed-id")
            .expect("entry should exist");
        assert_eq!(entry.id, "entry-fixed-id");
        assert_eq!(entry.title, "Example Site");
        assert_eq!(entry.username, "alice");
        assert_eq!(entry.url, "https://example.com");
        assert_eq!(entry.notes.as_deref(), Some("a note"));
        assert_eq!(entry.tags, vec!["work".to_string()]);
        assert!(entry.favorite);
        assert_eq!(entry.expiry_days, Some(90));
        assert_eq!(entry.tier, Tier::Mid);

        let decrypted_pw = crypto.decrypt_str(&entry.password).unwrap();
        assert_eq!(&*decrypted_pw, "correct horse battery staple");
    }

    #[test]
    fn apply_create_with_missing_required_field_fails_cleanly() {
        // No "password" field at all -- must fail with a clear error,
        // not panic or silently create an entry with a garbage password.
        let payload = serde_json::json!({
        "title": "Example",
        "username": "alice",
        "url": "https://example.com"
        });
        let item = make_create_item(&serde_json::to_vec(&payload).unwrap());
        let crypto = test_crypto();
        let mut vault = test_vault();

        let result = apply_approved_queue_item(&item, &crypto, &mut vault);
        assert!(result.is_err());
        assert!(vault.get_entry("entry-fixed-id").is_none());
    }

    #[test]
    fn apply_delete_soft_deletes_the_entry() {
        let crypto = test_crypto();
        let mut vault = test_vault();
        let encrypted_pw = crypto.encrypt_str("pw").unwrap();
        let mut entry = Entry::new(Tier::Mid, "Title", "user", encrypted_pw, "https://x.com");
        entry.id = "entry-to-delete".to_string();
        vault.add_entry(entry);

        let item = QueueItem::new_delete("device-a", Tier::Mid, "entry-to-delete");
        apply_approved_queue_item(&item, &crypto, &mut vault).unwrap();

        let entry = vault.get_entry("entry-to-delete").unwrap();
        assert!(
            entry.deleted_at.is_some(),
            "entry should be soft-deleted, not gone entirely"
        );
    }

    fn seed_entry(vault: &mut TieredVault, crypto: &VaultCrypto, id: &str, password: &str) -> i64 {
        let encrypted_pw = crypto.encrypt_str(password).unwrap();
        let mut entry = Entry::new(
            Tier::Mid,
            "Original Title",
            "alice",
            encrypted_pw,
            "https://example.com",
        );
        entry.id = id.to_string();
        let updated_at = entry.updated_at;
        vault.add_entry(entry);
        updated_at
    }

    fn update_item(entry_id: &str, crypto: &VaultCrypto, payload_json: &[u8]) -> QueueItem {
        QueueItem::new_create_or_update(
            "device-a",
            QueueOperation::Update,
            Tier::Mid,
            entry_id,
            crypto,
            payload_json,
        )
        .unwrap()
    }

    #[test]
    fn apply_update_with_matching_base_applies_cleanly() {
        let crypto = test_crypto();
        let mut vault = test_vault();
        let base = seed_entry(&mut vault, &crypto, "entry-1", "old-password");

        let payload = serde_json::json!({
        "title": "New Title", "username": "alice", "password": "old-password",
        "url": "https://example.com", "icon_url": null, "folder_id": null,
        "notes": null, "tags": [], "favorite": false, "expiry_days": null,
        "base_updated_at": base,
        });
        let item = update_item("entry-1", &crypto, &serde_json::to_vec(&payload).unwrap());

        let result = apply_approved_queue_item(&item, &crypto, &mut vault).unwrap();
        assert!(matches!(result, ApplyResult::Applied));
        assert_eq!(vault.get_entry("entry-1").unwrap().title, "New Title");
    }

    #[test]
    fn apply_update_with_stale_base_reports_conflict_and_does_not_touch_the_entry() {
        let crypto = test_crypto();
        let mut vault = test_vault();
        let real_base = seed_entry(&mut vault, &crypto, "entry-1", "old-password");

        // A base_updated_at that does NOT match the entry's real
        // updated_at -- simulates the entry having been changed on this
        // device (or by an earlier-applied sync) since the proposer took
        // its snapshot.
        let stale_base = real_base - 1000;
        let payload = serde_json::json!({
        "title": "Incoming Title", "username": "alice", "password": "old-password",
        "url": "https://example.com", "icon_url": null, "folder_id": null,
        "notes": null, "tags": [], "favorite": false, "expiry_days": null,
        "base_updated_at": stale_base,
        });
        let item = update_item("entry-1", &crypto, &serde_json::to_vec(&payload).unwrap());

        let result = apply_approved_queue_item(&item, &crypto, &mut vault).unwrap();
        assert!(matches!(result, ApplyResult::Conflict));
        // Entry must be completely untouched -- a Conflict is not a
        // partial apply.
        assert_eq!(vault.get_entry("entry-1").unwrap().title, "Original Title");
    }

    #[test]
    fn apply_update_missing_base_updated_at_applies_unconditionally() {
        // An old-format payload without base_updated_at at all (predates
        // this field) -- falls back to applying rather than refusing.
        let crypto = test_crypto();
        let mut vault = test_vault();
        seed_entry(&mut vault, &crypto, "entry-1", "old-password");

        let payload = serde_json::json!({
        "title": "New Title", "username": "alice", "password": "old-password",
        "url": "https://example.com", "icon_url": null, "folder_id": null,
        "notes": null, "tags": [], "favorite": false, "expiry_days": null,
        });
        let item = update_item("entry-1", &crypto, &serde_json::to_vec(&payload).unwrap());

        let result = apply_approved_queue_item(&item, &crypto, &mut vault).unwrap();
        assert!(matches!(result, ApplyResult::Applied));
    }

    #[test]
    fn apply_update_targeting_a_missing_entry_fails_cleanly() {
        let crypto = test_crypto();
        let mut vault = test_vault(); // no entries seeded at all

        let payload = serde_json::json!({
        "title": "X", "username": "x", "password": "x", "url": "https://x.com",
        "icon_url": null, "folder_id": null, "notes": null, "tags": [],
        "favorite": false, "expiry_days": null, "base_updated_at": 0,
        });
        let item = update_item(
            "does-not-exist",
            &crypto,
            &serde_json::to_vec(&payload).unwrap(),
        );

        let result = apply_approved_queue_item(&item, &crypto, &mut vault);
        assert!(
            result.is_err(),
            "updating a nonexistent entry must fail, not silently no-op"
        );
    }

    #[test]
    fn apply_update_that_changes_the_password_marks_password_changed() {
        let crypto = test_crypto();
        let mut vault = test_vault();
        let base = seed_entry(&mut vault, &crypto, "entry-1", "old-password");

        let payload = serde_json::json!({
        "title": "Original Title", "username": "alice", "password": "brand-new-password",
        "url": "https://example.com", "icon_url": null, "folder_id": null,
        "notes": null, "tags": [], "favorite": false, "expiry_days": null,
        "base_updated_at": base,
        });
        let item = update_item("entry-1", &crypto, &serde_json::to_vec(&payload).unwrap());
        apply_approved_queue_item(&item, &crypto, &mut vault).unwrap();

        let entry = vault.get_entry("entry-1").unwrap();
        assert_eq!(
            &*crypto.decrypt_str(&entry.password).unwrap(),
            "brand-new-password"
        );
        assert_eq!(
            entry.password_changed_at, entry.updated_at,
            "a real password change must bump password_changed_at to match"
        );
    }

    #[test]
    fn apply_update_that_does_not_change_the_password_does_not_reset_its_expiry_clock() {
        // The wholesale-replacement design always resends every field,
        // changed or not -- an update that only touched the title must
        // NOT spuriously reset the password's own expiry tracking just
        // because the (unchanged) password happened to be resent too.
        let crypto = test_crypto();
        let mut vault = test_vault();
        let base = seed_entry(&mut vault, &crypto, "entry-1", "same-password");
        let original_password_changed_at = vault.get_entry("entry-1").unwrap().password_changed_at;

        let payload = serde_json::json!({
        "title": "New Title Only", "username": "alice", "password": "same-password",
        "url": "https://example.com", "icon_url": null, "folder_id": null,
        "notes": null, "tags": [], "favorite": false, "expiry_days": null,
        "base_updated_at": base,
        });
        let item = update_item("entry-1", &crypto, &serde_json::to_vec(&payload).unwrap());
        apply_approved_queue_item(&item, &crypto, &mut vault).unwrap();

        let entry = vault.get_entry("entry-1").unwrap();
        assert_eq!(entry.title, "New Title Only");
        assert_eq!(
            entry.password_changed_at, original_password_changed_at,
            "password_changed_at must not move when the password itself didn't change"
        );
    }

    #[test]
    fn force_apply_update_bypasses_the_conflict_check() {
        let crypto = test_crypto();
        let mut vault = test_vault();
        let real_base = seed_entry(&mut vault, &crypto, "entry-1", "old-password");
        let stale_base = real_base - 1000; // deliberately wrong, like the conflict test above

        let payload = serde_json::json!({
        "title": "Forced Title", "username": "alice", "password": "old-password",
        "url": "https://example.com", "icon_url": null, "folder_id": null,
        "notes": null, "tags": [], "favorite": false, "expiry_days": null,
        "base_updated_at": stale_base,
        });
        let item = update_item("entry-1", &crypto, &serde_json::to_vec(&payload).unwrap());

        // The checked path would report Conflict for this (proven by the
        // test above with the identical stale-base setup) -- force_apply_update
        // must apply anyway, since that's its entire purpose.
        force_apply_update(&item, &crypto, &mut vault).unwrap();
        assert_eq!(vault.get_entry("entry-1").unwrap().title, "Forced Title");
    }
}
