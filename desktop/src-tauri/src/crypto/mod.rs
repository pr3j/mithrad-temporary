// src-tauri/src/crypto/mod.rs
pub mod aes;
pub mod argon2;
pub mod sharding;

pub use aes::{random_bytes, random_salt, EncryptedBlob, VaultCrypto};
pub use argon2::KeyDerivation;
pub use sharding::{EncodedShard, ShardManager};
