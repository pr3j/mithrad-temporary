// src-tauri/src/vault/entry.rs
// An Entry is one credential record inside a vault tier.

use crate::crypto::EncryptedBlob;
use chrono::Utc;
use serde::{Deserialize, Serialize};
use uuid::Uuid;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Tier {
    Low = 1,  // Junk / decoy
    Mid = 2,  // Daily use
    High = 3, // Crypto, banking, identity
}

impl Tier {
    pub fn index(self) -> usize {
        self as usize - 1
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum CustomFieldType {
    Text,
    Hidden,
    Boolean,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CustomField {
    pub id: String,
    pub label: String,
    pub kind: CustomFieldType,
    /// For Text/Boolean: stored as plaintext JSON inside `value`.
    /// For Hidden: this is an AES-256-GCM EncryptedBlob serialized to JSON.
    pub value: serde_json::Value,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum TotpKind {
    Totp, // standard RFC 6238
    Steam,
    Yandex,
    Motp,
}

impl Default for TotpKind {
    fn default() -> Self {
        TotpKind::Totp
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TotpConfigData {
    pub kind: TotpKind,
    pub digits: u32,
    pub period: u64,
    pub algorithm: String, // "SHA1" | "SHA256" | "SHA512"
    /// mOTP/Yandex pin, encrypted alongside the secret as a combined blob in totp_secret.
    pub pin_required: bool,
}

impl Default for TotpConfigData {
    fn default() -> Self {
        Self {
            kind: TotpKind::Totp,
            digits: 6,
            period: 30,
            algorithm: "SHA1".to_string(),
            pin_required: false,
        }
    }
}

/// A single record in an entry's edit history.
/// Sensitive values (passwords, hidden custom fields) are stored as
/// EncryptedBlob so the history log never leaks plaintext at rest.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct HistoryRecord {
    pub id: String,
    pub timestamp: i64,
    pub field: String, // "title" | "username" | "url" | "password" | "notes" | "tags" | "icon" | "expiry" | "totp" | "custom:<label>"
    pub old_value: HistoryValue,
    pub new_value: HistoryValue,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(tag = "kind", content = "data")]
pub enum HistoryValue {
    /// Plain (non-sensitive) string, title, URL, notes, tags, etc.
    Plain(String),
    /// Redacted marker for sensitive fields, we only note *that* it changed,
    /// not the old/new content. The current password is always accessible via
    /// the normal get_password flow; historical passwords are gone by design.
    Redacted,
    /// No previous value (field was unset).
    None,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Attachment {
    pub id: String,
    pub filename: String,
    pub mime_type: String,
    pub size: u64,
    /// Encrypted file bytes (AES-256-GCM), base64-free, stored as raw bytes in EncryptedBlob.
    pub data: EncryptedBlob,
}

/// What kind of credential this entry holds. Drives the form layout,
/// icon, and search filters. Stored as a plain string via serde so future
/// kinds can be added without breaking old vault files.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum EntryKind {
    Login,      // username + password + URL (default)
    CreditCard, // card number + cardholder + expiry + CVV
    Identity,   // name + address + DOB + ID numbers
    SshKey,     // public key (plain) + private key (encrypted)
    SecureNote, // notes-only, no credential fields
    Folder,     // grouping only, contains no secrets itself
}

impl Default for EntryKind {
    fn default() -> Self {
        Self::Login
    }
}

impl std::fmt::Display for EntryKind {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            Self::Login => write!(f, "Login"),
            Self::CreditCard => write!(f, "Credit Card"),
            Self::Identity => write!(f, "Identity"),
            Self::SshKey => write!(f, "SSH Key"),
            Self::SecureNote => write!(f, "Secure Note"),
            Self::Folder => write!(f, "Folder"),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Entry {
    pub id: String,
    pub tier: Tier,
    /// What kind of credential this entry represents. Drives which form
    /// fields are shown and which icon appears in the vault list.
    #[serde(default)]
    pub entry_kind: EntryKind,
    pub title: String,
    pub username: String,
    pub password: EncryptedBlob, // AES-256-GCM encrypted
    pub url: String,
    /// Optional display icon: a data-URI (base64 image) or a plain URL
    /// to a favicon. NOT a secret, purely cosmetic. Leave blank for
    /// sensitive entries. Never fetched at runtime; always supplied by
    /// the user from local disk or typed manually.
    #[serde(default)]
    pub icon_url: Option<String>,
    /// ID of the folder entry this entry belongs to. None = top-level (unfiled).
    /// The folder itself is also an Entry with entry_kind = EntryKind::Folder;
    /// this field just stores a reference to its id. Folders cannot nest.
    #[serde(default)]
    pub folder_id: Option<String>,
    pub totp_secret: Option<EncryptedBlob>,
    pub totp_config: Option<TotpConfigData>,
    pub notes: Option<String>,
    pub tags: Vec<String>,
    pub custom_fields: Vec<CustomField>,
    pub attachments: Vec<Attachment>,
    pub favorite: bool,
    /// Pinned entries sort before everything else inside their tier.
    #[serde(default)]
    pub pinned: bool,
    pub created_at: i64, // Unix timestamp (seconds)
    pub updated_at: i64,
    /// When the *password* was last changed (for expiry tracking), distinct from updated_at.
    pub password_changed_at: i64,
    /// Optional expiry period in days; None = no expiry tracking for this entry.
    pub expiry_days: Option<u32>,
    /// Soft-delete timestamp. None = live entry visible in the vault.
    /// Set by `delete_entry` (moves to Trash). Cleared by `restore_entry`.
    /// Entries with this set are excluded from `entries_in_tier()` and only
    /// returned by `trash_entries()`. They remain fully decryptable so restore
    /// is lossless. Permanent deletion via `delete_entry_forever` removes them.
    #[serde(default)]
    pub deleted_at: Option<i64>,
    /// Per-entry edit history (365-day log). Each field mutation appends one record.
    /// Capped at 500 records per entry to keep vault file size bounded.
    #[serde(default)]
    pub history: Vec<HistoryRecord>,
    /// Never surfaced as a visible label anywhere in the UI, that would
    /// defeat the point. Only used internally by global_panic_wipe to
    /// decide what survives a panic trigger. Mirrors the Flutter app's
    /// isDecoy field; see that side's decoy_vault_sync.dart for the fuller
    /// design story (desktop doesn't yet have Flutter's suffix-triggered
    /// covert path, see global_panic_wipe's doc comment).
    #[serde(default)]
    pub is_decoy: bool,
}

impl Entry {
    pub fn new(
        tier: Tier,
        title: impl Into<String>,
        username: impl Into<String>,
        password: EncryptedBlob,
        url: impl Into<String>,
    ) -> Self {
        let now = Utc::now().timestamp();
        Self {
            id: Uuid::new_v4().to_string(),
            tier,
            entry_kind: EntryKind::Login,
            title: title.into(),
            username: username.into(),
            password,
            url: url.into(),
            icon_url: None,
            folder_id: None,
            totp_secret: None,
            totp_config: None,
            notes: None,
            tags: vec![],
            custom_fields: vec![],
            attachments: vec![],
            favorite: false,
            pinned: false,
            created_at: now,
            updated_at: now,
            password_changed_at: now,
            expiry_days: None,
            deleted_at: None,
            history: vec![],
            is_decoy: false,
        }
    }

    /// Append a history record, pruning to max 500 and entries older than 365 days.
    pub fn record_history(&mut self, field: &str, old: HistoryValue, new: HistoryValue) {
        let cutoff = Utc::now().timestamp() - 365 * 86_400;
        self.history.retain(|r| r.timestamp > cutoff);
        if self.history.len() >= 500 {
            self.history.remove(0);
        }
        self.history.push(HistoryRecord {
            id: Uuid::new_v4().to_string(),
            timestamp: Utc::now().timestamp(),
            field: field.to_string(),
            old_value: old,
            new_value: new,
        });
    }

    pub fn touch(&mut self) {
        self.updated_at = Utc::now().timestamp();
    }

    /// Call when the password field itself changes (resets expiry clock).
    pub fn mark_password_changed(&mut self) {
        let now = Utc::now().timestamp();
        self.updated_at = now;
        self.password_changed_at = now;
    }

    /// Age of the current password in days.
    pub fn password_age_days(&self) -> i64 {
        let now = Utc::now().timestamp();
        (now - self.password_changed_at) / 86_400
    }

    /// Days remaining until expiry, if expiry tracking is enabled.
    pub fn days_until_expiry(&self) -> Option<i64> {
        self.expiry_days
            .map(|d| d as i64 - self.password_age_days())
    }
}

/// Safe summary of an entry, never exposes the encrypted password blob over IPC.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct EntrySummary {
    pub id: String,
    pub tier: Tier,
    pub entry_kind: EntryKind,
    pub folder_id: Option<String>,
    pub title: String,
    pub username: String,
    pub url: String,
    pub icon_url: Option<String>,
    /// Notes are included in the summary (not lazy-loaded) since they're
    /// core entry content the detail view needs immediately, and unlike
    /// passwords/attachments they were never treated as a separate secret
    /// tier requiring an explicit reveal action.
    pub notes: Option<String>,
    pub has_totp: bool,
    pub tags: Vec<String>,
    pub favorite: bool,
    #[serde(default)]
    pub pinned: bool,
    pub updated_at: i64,
    pub password_age_days: i64,
    pub days_until_expiry: Option<i64>,
    pub custom_field_count: usize,
    pub attachment_count: usize,
}

/// Summary of a soft-deleted entry in the Trash. Carries all the same metadata
/// as EntrySummary plus the timestamp when it was moved to the bin.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TrashSummary {
    pub id: String,
    pub tier: Tier,
    #[serde(default)]
    pub entry_kind: EntryKind,
    #[serde(default)]
    pub folder_id: Option<String>,
    pub title: String,
    pub username: String,
    pub url: String,
    pub deleted_at: i64,
    pub has_totp: bool,
    pub favorite: bool,
}

impl From<&Entry> for TrashSummary {
    fn from(e: &Entry) -> Self {
        Self {
            id: e.id.clone(),
            tier: e.tier,
            entry_kind: e.entry_kind,
            folder_id: e.folder_id.clone(),
            title: e.title.clone(),
            username: e.username.clone(),
            url: e.url.clone(),
            deleted_at: e.deleted_at.unwrap_or(0),
            has_totp: e.totp_secret.is_some(),
            favorite: e.favorite,
        }
    }
}

impl From<&Entry> for EntrySummary {
    fn from(e: &Entry) -> Self {
        Self {
            id: e.id.clone(),
            tier: e.tier,
            entry_kind: e.entry_kind,
            folder_id: e.folder_id.clone(),
            title: e.title.clone(),
            username: e.username.clone(),
            url: e.url.clone(),
            icon_url: e.icon_url.clone(),
            notes: e.notes.clone(),
            has_totp: e.totp_secret.is_some(),
            tags: e.tags.clone(),
            favorite: e.favorite,
            pinned: e.pinned,
            updated_at: e.updated_at,
            password_age_days: e.password_age_days(),
            days_until_expiry: e.days_until_expiry(),
            custom_field_count: e.custom_fields.len(),
            attachment_count: e.attachments.len(),
        }
    }
}
