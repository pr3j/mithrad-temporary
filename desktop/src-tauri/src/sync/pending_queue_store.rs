// src-tauri/src/sync/pending_queue_store.rs
//
// Items pushed to the admin device, awaiting a human decision. Separate
// from the vault itself, these are pending changes, not yet real
// entries, and this file holds no vault secrets since QueueItem
// payloads are already encrypted under the vault master key (see
// queue_item.rs). Mirrors lib/sync/pending_queue_store.dart.

use crate::sync::queue_item::QueueItem;
use anyhow::Result;
use std::fs;
use std::path::Path;

pub struct PendingQueueStore;

impl PendingQueueStore {
    fn file(data_dir: &Path) -> std::path::PathBuf {
        data_dir.join("sync").join("pending_queue.json")
    }

    pub fn load_all(data_dir: &Path) -> Vec<QueueItem> {
        let Ok(contents) = fs::read_to_string(Self::file(data_dir)) else {
            return vec![];
        };
        serde_json::from_str(&contents).unwrap_or_default()
    }

    pub fn add(data_dir: &Path, item: QueueItem) -> Result<()> {
        let mut all = Self::load_all(data_dir);
        all.retain(|i| i.id != item.id);
        all.push(item);
        Self::save_all(data_dir, &all)
    }

    pub fn remove(data_dir: &Path, item_id: &str) -> Result<()> {
        let mut all = Self::load_all(data_dir);
        all.retain(|i| i.id != item_id);
        Self::save_all(data_dir, &all)
    }

    fn save_all(data_dir: &Path, items: &[QueueItem]) -> Result<()> {
        let sync_dir = data_dir.join("sync");
        fs::create_dir_all(&sync_dir)?;
        fs::write(Self::file(data_dir), serde_json::to_vec(items)?)?;
        Ok(())
    }
}
