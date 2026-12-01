// src-tauri/src/vault/mod.rs
pub mod backup;
pub mod chaos;
pub mod entry;
pub mod lock;
pub mod rekey;
pub mod tiered;
pub mod wipe;

pub use backup::BackupSystem;
pub use chaos::{ChaosEngine, ChaosResult, ChaosStep};
pub use entry::{
    Attachment, CustomField, CustomFieldType, Entry, EntryKind, EntrySummary, HistoryRecord,
    HistoryValue, Tier, TotpConfigData, TotpKind, TrashSummary,
};
pub use lock::{AutoLock, ClipboardManager};
pub use rekey::{validate_new_password, RekeyResult};
pub use tiered::TieredVault;
pub use wipe::{WipeManager, WipeResult};
