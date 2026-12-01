// src-tauri/src/crypto/sharding.rs
// Shamir Secret Sharing, 2-of-3 by default.
// Any M shards reconstruct the secret; M-1 shards reveal NOTHING.

use anyhow::{anyhow, Result};
use base64::{engine::general_purpose::STANDARD as B64, Engine};
use serde::{Deserialize, Serialize};
use sharks::{Share, Sharks};
use zeroize::Zeroizing;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct EncodedShard(pub String); // Base64-encoded shard for storage

pub struct ShardManager {
    threshold: u8, // M (minimum shards needed)
    total: u8,     // N (total shards created)
}

impl ShardManager {
    pub fn new(threshold: u8, total: u8) -> Self {
        assert!(threshold <= total, "threshold cannot exceed total shards");
        assert!(threshold >= 2, "threshold must be at least 2");
        Self { threshold, total }
    }

    /// Default: 2-of-3
    pub fn default_2of3() -> Self {
        Self::new(2, 3)
    }

    /// Split a secret into N shards; any M can reconstruct it.
    pub fn split(&self, secret: &[u8]) -> Result<Vec<EncodedShard>> {
        let sharks = Sharks(self.threshold);
        let dealer = sharks.dealer(secret);

        let shards: Vec<EncodedShard> = dealer
            .take(self.total as usize)
            .map(|share| {
                let bytes = Vec::from(&share);
                EncodedShard(B64.encode(&bytes))
            })
            .collect();

        Ok(shards)
    }

    /// Reconstruct secret from at least M shards.
    pub fn combine(&self, encoded_shards: &[EncodedShard]) -> Result<Zeroizing<Vec<u8>>> {
        if encoded_shards.len() < self.threshold as usize {
            return Err(anyhow!(
                "Need at least {} shards, got {}",
                self.threshold,
                encoded_shards.len()
            ));
        }

        let sharks = Sharks(self.threshold);

        let shares: Result<Vec<Share>> = encoded_shards
            .iter()
            .map(|e| {
                let bytes = B64
                    .decode(&e.0)
                    .map_err(|_| anyhow!("Invalid base64 shard"))?;
                Share::try_from(bytes.as_slice()).map_err(|_| anyhow!("Invalid shard bytes"))
            })
            .collect();

        let secret = sharks
            .recover(shares?.as_slice())
            .map_err(|_| anyhow!("Failed to reconstruct secret from shards"))?;

        Ok(Zeroizing::new(secret))
    }
}
