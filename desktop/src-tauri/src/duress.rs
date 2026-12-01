// src-tauri/src/duress.rs
//
// Covert duress trigger, porting the Flutter app's suffix-in-password
// mechanism to desktop. Same design, same reasoning: typing
// [anything][configured suffix] as the password triggers a silent panic
// response regardless of whether the part before the suffix is the real
// password or garbage, so it has to be checkable BEFORE any real
// password verification happens, from the vault file alone.
//
// Unlike EmergencyBlob/PasskeyConfig (which grant real access via a
// wrapped master key), the duress suffix hash below grants no access at
// all, it's purely a trigger. What it exposes to someone with file
// access is "a duress feature might be configured, N characters long", 
// not the suffix itself and not the master password.
//
// The hash uses the same Argon2id KeyDerivation the rest of this codebase
// uses for salted verifiers stored in the clear (see auth_chain.rs's
// hash_answer) rather than a fast hash, this sits in a discoverable
// place (the vault file header) and a short duress phrase deserves the
// same offline-guessing resistance the master password gets, not a
// faster, cheaper check.

use crate::crypto::argon2::KeyDerivation;
use anyhow::Result;
use rand::RngCore;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DuressConfig {
 pub suffix_len: u8,
 pub salt: String, // hex
 pub hash: String, // hex
}

impl DuressConfig {
 pub fn create(suffix: &str) -> Result<Self> {
 let mut salt = [0u8; 32];
 rand::thread_rng().fill_bytes(&mut salt);
 let hash = hash_suffix(suffix, &salt)?;
 Ok(Self {
 suffix_len: suffix.len().min(255) as u8,
 salt: hex::encode(salt),
 hash,
 })
 }

 /// Checks whether the last `suffix_len` bytes of `typed_input` match
 /// the configured suffix. Never panics on malformed state, a
 /// corrupt/short salt or hash just fails the match rather than
 /// crashing an unlock attempt. Also never panics on multi-byte UTF-8
 /// input (passwords can contain emoji, accented letters, non-Latin
 /// scripts), Rust string slicing panics on a byte offset that
 /// doesn't land on a char boundary, so that's checked explicitly
 /// rather than trusted to line up.
 pub fn matches(&self, typed_input: &str) -> bool {
 let len = self.suffix_len as usize;
 if typed_input.len() < len {
 return false;
 }
 let boundary = typed_input.len() - len;
 if !typed_input.is_char_boundary(boundary) {
 return false;
 }
 let candidate = &typed_input[boundary..];

 let salt_bytes = match hex::decode(&self.salt) {
 Ok(b) => b,
 Err(_) => return false,
 };
 let salt_arr: [u8; 32] = match salt_bytes.try_into() {
 Ok(a) => a,
 Err(_) => return false,
 };

 match hash_suffix(candidate, &salt_arr) {
 Ok(computed) => constant_time_eq(computed.as_bytes(), self.hash.as_bytes()),
 Err(_) => false,
 }
 }
}

fn hash_suffix(suffix: &str, salt: &[u8; 32]) -> Result<String> {
 let key = KeyDerivation::new().derive_key(suffix, salt)?;
 Ok(hex::encode(*key))
}

fn constant_time_eq(a: &[u8], b: &[u8]) -> bool {
 if a.len() != b.len() {
 return false;
 }
 let mut diff = 0u8;
 for (x, y) in a.iter().zip(b.iter()) {
 diff |= x ^ y;
 }
 diff == 0
}
