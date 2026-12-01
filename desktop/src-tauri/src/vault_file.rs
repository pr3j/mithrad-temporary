// src-tauri/src/vault_file.rs
//
// On-disk vault file format.
//
// v4 (current):
// [0..5) magic "MTHR4"
// [5..37) master_salt (32 bytes, raw)
// [37..41) emergency_len: u32 big-endian (0 if none)
// [41..41+E) emergency_blob JSON (only if emergency_len > 0)
// [41+E..45+E) passkey_len: u32 big-endian (0 if none)
// [45+E..45+E+P) passkey_config JSON (only if passkey_len > 0)
// [45+E+P..49+E+P) duress_len: u32 big-endian (0 if none)
// [49+E+P..49+E+P+D) duress_config JSON (only if duress_len > 0)
// [49+E+P+D..53+E+P+D) gesture_len: u32 big-endian (0 if none)
// [53+E+P+D..53+E+P+D+G) gesture_config JSON (only if gesture_len > 0)
// [53+E+P+D+G..) main encrypted vault body (AES-256-GCM JSON blob)
//
// The emergency_blob, passkey_config, AND duress_config sections are all
// intentionally OUTSIDE the master-key-encrypted body, each has to work
// WITHOUT the master password already being known:
// • emergency_blob: the master key inside it is wrapped with a recovery
// key that only exists in Shamir-shared form.
// • passkey_config: the master key inside it is wrapped with either a
// WebAuthn PRF output (hardware-bound, unrecoverable without touching
// the same authenticator) or a random key living in the OS keychain
// (which itself requires an OS-level unlock to read).
// • duress_config: has to be checkable against whatever was just typed
// as a password, including a wrong one, before that password is
// verified at all. See auth_chain.rs's DuressConfig for the full
// design (ported from the Flutter app's covert-suffix mechanism).
// • gesture_config: the reveal gesture for hidden-vault mode, checkable
// while the real vault is hidden, i.e. with no master password verified
// at all. See auth_chain.rs's GestureConfig.
// None of these sections holds a directly usable plaintext secret.
//
// v3 (previous, still readable, upgraded to v4 transparently on next
// save, duress_config defaults to None since v3 files predate it):
// [0..5) magic "MTHR3"
// [5..37) master_salt
// [37..41) emergency_len
// [41..41+E) emergency_blob JSON
// [41+E..45+E) passkey_len
// [45+E..45+E+P) passkey_config JSON
// [45+E+P..) body
//
// v2 (still readable, upgraded transparently on next save):
// [0..5) magic "MTHR2"
// [5..37) master_salt
// [37..41) emergency_len
// [41..41+L) emergency_blob JSON
// [41+L..) body
//
// v1 (legacy, still readable):
// [0..32) master_salt (32 bytes, raw)
// [32..) main encrypted vault body
// No magic, no emergency/passkey/duress sections.
//
// Pre-v1 (super-legacy, unsupported): raw JSON starting with '{' or '['.

use crate::auth_chain::{DuressConfig, EmergencyBlob};
use crate::passkey::PasskeyConfig;

const MAGIC_V4: &[u8; 5] = b"MTHR4";
const MAGIC_V3: &[u8; 5] = b"MTHR3";
const MAGIC_V2: &[u8; 5] = b"MTHR2";

pub struct ParsedV4 {
    pub master_salt: [u8; 32],
    pub emergency_blob: Option<EmergencyBlob>,
    pub passkey_config: Option<PasskeyConfig>,
    pub duress_config: Option<DuressConfig>,
    pub gesture_config: Option<crate::auth_chain::GestureConfig>,
    pub body: Vec<u8>,
}

pub enum ParseOutcome {
    V4(ParsedV4),
    V3 {
        master_salt: [u8; 32],
        emergency_blob: Option<EmergencyBlob>,
        passkey_config: Option<PasskeyConfig>,
        body: Vec<u8>,
    },
    LegacyV2 {
        master_salt: [u8; 32],
        emergency_blob: Option<EmergencyBlob>,
        body: Vec<u8>,
    },
    LegacyV1 {
        master_salt: [u8; 32],
        body: Vec<u8>,
    },
    SuperLegacyUnsupported,
    TooSmall,
}

pub fn parse(bytes: &[u8]) -> ParseOutcome {
    if bytes.len() >= 5 && &bytes[0..5] == MAGIC_V4 {
        const BASE: usize = 5 + 32 + 4; // magic + salt + emergency_len
        if bytes.len() < BASE {
            return ParseOutcome::TooSmall;
        }

        let mut salt = [0u8; 32];
        salt.copy_from_slice(&bytes[5..37]);

        let elen = u32::from_be_bytes(bytes[37..41].try_into().unwrap()) as usize;
        if bytes.len() < BASE + elen + 4 {
            return ParseOutcome::TooSmall;
        }

        let emergency_blob = if elen > 0 {
            serde_json::from_slice::<EmergencyBlob>(&bytes[BASE..BASE + elen]).ok()
        } else {
            None
        };

        let plen_offset = BASE + elen;
        let plen =
            u32::from_be_bytes(bytes[plen_offset..plen_offset + 4].try_into().unwrap()) as usize;
        let passkey_offset = plen_offset + 4;
        if bytes.len() < passkey_offset + plen + 4 {
            return ParseOutcome::TooSmall;
        }

        let passkey_config = if plen > 0 {
            serde_json::from_slice::<PasskeyConfig>(&bytes[passkey_offset..passkey_offset + plen])
                .ok()
        } else {
            None
        };

        let dlen_offset = passkey_offset + plen;
        let dlen =
            u32::from_be_bytes(bytes[dlen_offset..dlen_offset + 4].try_into().unwrap()) as usize;
        let duress_offset = dlen_offset + 4;
        if bytes.len() < duress_offset + dlen {
            return ParseOutcome::TooSmall;
        }

        let duress_config = if dlen > 0 {
            serde_json::from_slice::<DuressConfig>(&bytes[duress_offset..duress_offset + dlen]).ok()
        } else {
            None
        };

        // Gesture section (added after duress). This must stay
        // backward-compatible with v4 files written BEFORE the gesture
        // section existed: those have the encrypted body starting directly
        // at glen_offset, so the "gesture length" bytes of an old file are
        // really the first four bytes of the body, always '{' + quote
        // bytes for an EncryptedBlob JSON, which reads as a >2 GB candidate
        // length. So: accept a gesture section only if a non-huge length
        // fits inside the file AND (for non-empty lengths) the bytes
        // actually parse as GestureConfig; otherwise treat everything from
        // glen_offset on as the body, exactly like the pre-gesture reader
        // did. Getting this wrong made every pre-existing v4 vault report
        // "corrupted" after the upgrade, regression-tested below.
        let glen_offset = duress_offset + dlen;
        let (gesture_config, body_start) = if bytes.len() >= glen_offset + 4 {
            let glen = u32::from_be_bytes(bytes[glen_offset..glen_offset + 4].try_into().unwrap())
                as usize;
            let gesture_offset = glen_offset + 4;
            let fits = gesture_offset + glen <= bytes.len();
            let parses = glen > 0
                && fits
                && serde_json::from_slice::<crate::auth_chain::GestureConfig>(
                    &bytes[gesture_offset..gesture_offset + glen],
                )
                .is_ok();
            if glen == 0 && fits {
                // New-format file with no gesture configured.
                (None, gesture_offset)
            } else if parses {
                let gc = serde_json::from_slice::<crate::auth_chain::GestureConfig>(
                    &bytes[gesture_offset..gesture_offset + glen],
                )
                .ok();
                (gc, gesture_offset + glen)
            } else {
                // Pre-gesture v4 file: the body starts at glen_offset,
                // including the four bytes we just peeked at.
                (None, glen_offset)
            }
        } else {
            (None, glen_offset)
        };

        let body = bytes[body_start..].to_vec();
        return ParseOutcome::V4(ParsedV4 {
            master_salt: salt,
            emergency_blob,
            passkey_config,
            duress_config,
            gesture_config,
            body,
        });
    }

    if bytes.len() >= 5 && &bytes[0..5] == MAGIC_V3 {
        const BASE: usize = 5 + 32 + 4;
        if bytes.len() < BASE {
            return ParseOutcome::TooSmall;
        }

        let mut salt = [0u8; 32];
        salt.copy_from_slice(&bytes[5..37]);

        let elen = u32::from_be_bytes(bytes[37..41].try_into().unwrap()) as usize;
        if bytes.len() < BASE + elen + 4 {
            return ParseOutcome::TooSmall;
        }

        let emergency_blob = if elen > 0 {
            serde_json::from_slice::<EmergencyBlob>(&bytes[BASE..BASE + elen]).ok()
        } else {
            None
        };

        let plen_offset = BASE + elen;
        let plen =
            u32::from_be_bytes(bytes[plen_offset..plen_offset + 4].try_into().unwrap()) as usize;
        let passkey_offset = plen_offset + 4;
        if bytes.len() < passkey_offset + plen {
            return ParseOutcome::TooSmall;
        }

        let passkey_config = if plen > 0 {
            serde_json::from_slice::<PasskeyConfig>(&bytes[passkey_offset..passkey_offset + plen])
                .ok()
        } else {
            None
        };

        let body = bytes[passkey_offset + plen..].to_vec();
        return ParseOutcome::V3 {
            master_salt: salt,
            emergency_blob,
            passkey_config,
            body,
        };
    }

    if bytes.len() >= 5 && &bytes[0..5] == MAGIC_V2 {
        const HEADER_LEN: usize = 5 + 32 + 4;
        if bytes.len() < HEADER_LEN {
            return ParseOutcome::TooSmall;
        }
        let mut salt = [0u8; 32];
        salt.copy_from_slice(&bytes[5..37]);

        let elen = u32::from_be_bytes(bytes[37..41].try_into().unwrap()) as usize;
        if bytes.len() < HEADER_LEN + elen {
            return ParseOutcome::TooSmall;
        }

        let emergency_blob = if elen > 0 {
            serde_json::from_slice::<EmergencyBlob>(&bytes[HEADER_LEN..HEADER_LEN + elen]).ok()
        } else {
            None
        };

        let body = bytes[HEADER_LEN + elen..].to_vec();
        return ParseOutcome::LegacyV2 {
            master_salt: salt,
            emergency_blob,
            body,
        };
    }

    if bytes.len() >= 33 {
        let mut salt = [0u8; 32];
        salt.copy_from_slice(&bytes[..32]);
        return ParseOutcome::LegacyV1 {
            master_salt: salt,
            body: bytes[32..].to_vec(),
        };
    }

    if bytes.first() == Some(&b'{') || bytes.first() == Some(&b'[') {
        return ParseOutcome::SuperLegacyUnsupported;
    }

    ParseOutcome::TooSmall
}

/// Build a v4 file from its parts. Always writes the current format,
/// legacy v1/v2/v3 files are transparently upgraded the first time they're saved.
pub fn build(
    master_salt: &[u8; 32],
    emergency_blob: &Option<EmergencyBlob>,
    passkey_config: &Option<PasskeyConfig>,
    duress_config: &Option<DuressConfig>,
    gesture_config: &Option<crate::auth_chain::GestureConfig>,
    body: &[u8],
) -> Vec<u8> {
    let emergency_json = match emergency_blob {
        Some(eb) => serde_json::to_vec(eb).unwrap_or_default(),
        None => Vec::new(),
    };
    let passkey_json = match passkey_config {
        Some(pc) => serde_json::to_vec(pc).unwrap_or_default(),
        None => Vec::new(),
    };
    let duress_json = match duress_config {
        Some(dc) => serde_json::to_vec(dc).unwrap_or_default(),
        None => Vec::new(),
    };
    let gesture_json = match gesture_config {
        Some(gc) => serde_json::to_vec(gc).unwrap_or_default(),
        None => Vec::new(),
    };

    let mut out = Vec::with_capacity(
        5 + 32
            + 4
            + emergency_json.len()
            + 4
            + passkey_json.len()
            + 4
            + duress_json.len()
            + 4
            + gesture_json.len()
            + body.len(),
    );
    out.extend_from_slice(MAGIC_V4);
    out.extend_from_slice(master_salt);
    out.extend_from_slice(&(emergency_json.len() as u32).to_be_bytes());
    out.extend_from_slice(&emergency_json);
    out.extend_from_slice(&(passkey_json.len() as u32).to_be_bytes());
    out.extend_from_slice(&passkey_json);
    out.extend_from_slice(&(duress_json.len() as u32).to_be_bytes());
    out.extend_from_slice(&duress_json);
    out.extend_from_slice(&(gesture_json.len() as u32).to_be_bytes());
    out.extend_from_slice(&gesture_json);
    out.extend_from_slice(body);
    out
}

/// Read just the emergency-access metadata (threshold/total) from a vault
/// file on disk, without needing the master password.
pub fn read_emergency_metadata(path: &std::path::Path) -> Option<(u8, u8)> {
    let bytes = std::fs::read(path).ok()?;
    match parse(&bytes) {
        ParseOutcome::V4(p) => p.emergency_blob.map(|eb| (eb.threshold, eb.total)),
        ParseOutcome::V3 { emergency_blob, .. } => {
            emergency_blob.map(|eb| (eb.threshold, eb.total))
        }
        ParseOutcome::LegacyV2 { emergency_blob, .. } => {
            emergency_blob.map(|eb| (eb.threshold, eb.total))
        }
        _ => None,
    }
}

/// Read just the passkey config from a vault file on disk, without needing
/// the master password, this is exactly what the unlock screen needs to
/// decide whether to offer a "Unlock with Touch ID" button before the user
/// has typed anything.
pub fn read_passkey_config(path: &std::path::Path) -> Option<PasskeyConfig> {
    let bytes = std::fs::read(path).ok()?;
    match parse(&bytes) {
        ParseOutcome::V4(p) => p.passkey_config,
        ParseOutcome::V3 { passkey_config, .. } => passkey_config,
        _ => None, // passkeys require v3+; older vaults simply don't have one yet
    }
}

/// Read just the duress config from a vault file on disk, without needing
/// the master password, unlock_vault checks this before verifying the
/// password itself. Only present on v4+ files (older vaults predate the
/// covert duress trigger and simply don't have one yet).
pub fn read_duress_config(path: &std::path::Path) -> Option<DuressConfig> {
    let bytes = std::fs::read(path).ok()?;
    match parse(&bytes) {
        ParseOutcome::V4(p) => p.duress_config,
        _ => None,
    }
}

/// Read just the gesture config from a vault file on disk, without needing
/// the master password, the hidden-mode unlock flow has to be able to
/// verify the reveal gesture while the real vault is hidden (i.e. before
///, and without, any correct master password having been entered).
pub fn read_gesture_config(path: &std::path::Path) -> Option<crate::auth_chain::GestureConfig> {
    let bytes = std::fs::read(path).ok()?;
    match parse(&bytes) {
        ParseOutcome::V4(p) => p.gesture_config,
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::auth_chain::StepKind;

    /// A realistic encrypted-body JSON (EncryptedBlob shape: starts with '{').
    fn fake_body() -> Vec<u8> {
        br#"{"nonce":"8k1QxL0pT2w=","ciphertext":"qZ8x1mN4vC7bR3tY6uI0oP9aS2dF5gH8jK1l"}"#.to_vec()
    }

    /// THE regression: a v4 file written BEFORE the gesture section existed
    /// has its encrypted body starting right after the duress length. The
    /// first body bytes are '{"...', which must NEVER be misread as a gesture
    /// length, doing exactly that made every pre-existing vault report
    /// "corrupted or too small" after the upgrade.
    #[test]
    fn test_parse_v4_without_gesture_section() {
        let mut out = Vec::new();
        out.extend_from_slice(MAGIC_V4);
        out.extend_from_slice(&[7u8; 32]); // master salt (content irrelevant here)
        out.extend_from_slice(&0u32.to_be_bytes()); // emergency_len
        out.extend_from_slice(&0u32.to_be_bytes()); // passkey_len
        out.extend_from_slice(&0u32.to_be_bytes()); // duress_len
        let body = fake_body();
        out.extend_from_slice(&body);

        match parse(&out) {
            ParseOutcome::V4(p) => {
                assert!(p.gesture_config.is_none());
                assert_eq!(
                    p.body, body,
                    "body must include ALL bytes from the duress section on"
                );
            }
            _ => panic!("pre-gesture v4 file must parse as V4"),
        }
    }

    /// New-format file WITH a configured gesture: round-trips through
    /// build() and parse(), gesture intact and body byte-identical.
    #[test]
    fn test_parse_v4_with_gesture_section() {
        let gesture = crate::auth_chain::GestureConfig::create(
            StepKind::Password,
            "test-gesture-value",
            &[9u8; 32],
        )
        .unwrap();
        let body = fake_body();
        let out = build(&[7u8; 32], &None, &None, &None, &Some(gesture), &body);

        match parse(&out) {
            ParseOutcome::V4(p) => {
                let gc = p.gesture_config.expect("gesture must survive a round-trip");
                assert!(matches!(gc.kind, StepKind::Password));
                assert!(gc.matches("test-gesture-value"));
                assert!(!gc.matches("wrong-gesture-value"));
                assert_eq!(p.body, body);
            }
            _ => panic!("new-format v4 file must parse as V4"),
        }
    }

    /// New-format file with NO gesture configured (build() writes an
    /// explicit zero-length gesture section): parses cleanly, body intact.
    #[test]
    fn test_parse_v4_with_zero_gesture_len() {
        let body = fake_body();
        let out = build(&[7u8; 32], &None, &None, &None, &None, &body);
        match parse(&out) {
            ParseOutcome::V4(p) => {
                assert!(p.gesture_config.is_none());
                assert_eq!(p.body, body);
            }
            _ => panic!("zero-gesture v4 file must parse as V4"),
        }
    }
}
