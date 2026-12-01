// src-tauri/src/license.rs
//
// Offline license verification for Mithrad. A license is a signed JSON file
// issued by the Dahgan licensing engine. The app ships only the Ed25519 public
// key, verifies the signature locally and never needs the network.

use std::collections::BTreeMap;
use std::path::Path;

use base64::{engine::general_purpose::STANDARD, Engine as _};
use chrono::{DateTime, Utc};
use ed25519_dalek::{Signature, Verifier, VerifyingKey};
use serde::{Deserialize, Serialize};
use serde_json::Value;

/// Dahgan license signing public key. This is public by design: it can only
/// verify licenses, never create them.
pub const PUBLIC_KEY_B64: &str = "7xyEGDOwMDW/ZK1UJ75HP6XEvwD2cCopPpgPO0uO5n4=";

/// The product name the licensing engine must put in a Mithrad license.
pub const PRODUCT_NAME: &str = "MITHRAD";

/// A license file as issued by the host. The signed fields are fixed and
/// explicit; protected_payloads is added after signing and must stay out of
/// the canonical bytes.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct License {
    pub license_id: String,
    pub account_public_id: String,
    pub customer_email: Option<String>,
    pub product: String,
    pub edition: String,
    pub purchase_date: String,
    pub issue_date: String,
    pub version: u32,
    pub allowed_activations: u32,
    pub expires_at: Option<String>,
    pub features: Vec<String>,
    pub signature: String,
    #[serde(default)]
    pub protected_payloads: BTreeMap<String, String>,
}

/// Safe view of the license for the frontend. Never includes the signature.
#[derive(Debug, Clone, Serialize)]
pub struct LicenseStatus {
    pub licensed: bool,
    pub reason: Option<String>,
    pub license_id: Option<String>,
    pub account_public_id: Option<String>,
    pub product: Option<String>,
    pub edition: Option<String>,
    pub expires_at: Option<String>,
}

impl LicenseStatus {
    pub fn blocked(reason: &str) -> Self {
        Self {
            licensed: false,
            reason: Some(reason.to_string()),
            license_id: None,
            account_public_id: None,
            product: None,
            edition: None,
            expires_at: None,
        }
    }

    pub fn active(license: &License) -> Self {
        Self {
            licensed: true,
            reason: None,
            license_id: Some(license.license_id.clone()),
            account_public_id: Some(license.account_public_id.clone()),
            product: Some(license.product.clone()),
            edition: Some(license.edition.clone()),
            expires_at: license.expires_at.clone(),
        }
    }
}

/// Canonical bytes for signing. Sorted keys, no whitespace, raw UTF-8. Only
/// the fields that the host signs are included.
fn canonical_bytes(license: &License) -> Result<Vec<u8>, String> {
    let mut map: BTreeMap<String, Value> = BTreeMap::new();
    map.insert("license_id".into(), Value::String(license.license_id.clone()));
    map.insert(
        "account_public_id".into(),
        Value::String(license.account_public_id.clone()),
    );
    map.insert(
        "customer_email".into(),
        match &license.customer_email {
            Some(email) => Value::String(email.clone()),
            None => Value::Null,
        },
    );
    map.insert("product".into(), Value::String(license.product.clone()));
    map.insert("edition".into(), Value::String(license.edition.clone()));
    map.insert(
        "purchase_date".into(),
        Value::String(license.purchase_date.clone()),
    );
    map.insert("issue_date".into(), Value::String(license.issue_date.clone()));
    map.insert("version".into(), Value::from(license.version));
    map.insert(
        "allowed_activations".into(),
        Value::from(license.allowed_activations),
    );
    map.insert(
        "expires_at".into(),
        match &license.expires_at {
            Some(expires_at) => Value::String(expires_at.clone()),
            None => Value::Null,
        },
    );
    map.insert(
        "features".into(),
        Value::Array(
            license
                .features
                .iter()
                .map(|feature| Value::String(feature.clone()))
                .collect(),
        ),
    );
    serde_json::to_vec(&map).map_err(|_| "invalid_license_file".to_string())
}

/// Verifies the signature against a given public key. Exposed for tests and
/// for the license check itself.
pub fn verify_license_with_key(license_json: &str, public_key_b64: &str) -> Result<License, String> {
    let license: License =
        serde_json::from_str(license_json).map_err(|_| "invalid_license_file".to_string())?;

    if license.signature.trim().is_empty() {
        return Err("invalid_signature".to_string());
    }

    let signature_bytes = STANDARD
        .decode(&license.signature)
        .map_err(|_| "invalid_signature".to_string())?;
    let signature_array: [u8; 64] = signature_bytes
        .try_into()
        .map_err(|_| "invalid_signature".to_string())?;
    let signature = Signature::from_bytes(&signature_array);

    let public_key_bytes = STANDARD
        .decode(public_key_b64)
        .map_err(|_| "invalid_signature".to_string())?;
    let public_key_array: [u8; 32] = public_key_bytes
        .try_into()
        .map_err(|_| "invalid_signature".to_string())?;
    let verifying_key = VerifyingKey::from_bytes(&public_key_array)
        .map_err(|_| "invalid_signature".to_string())?;

    let message = canonical_bytes(&license)?;

    verifying_key
        .verify(&message, &signature)
        .map_err(|_| "invalid_signature".to_string())?;

    Ok(license)
}

/// Verifies a license file with the shipping public key.
pub fn verify_license_file(path: &Path) -> Result<License, String> {
    let contents = std::fs::read_to_string(path).map_err(|_| "unreadable_license_file".to_string())?;
    verify_license_with_key(&contents, PUBLIC_KEY_B64)
}

impl License {
    /// Checks that this license is for Mithrad and has not expired.
    pub fn validate_for_app(&self) -> Result<(), String> {
        let product = self.product.trim().to_ascii_uppercase();
        if product != PRODUCT_NAME && !product.starts_with(&format!("{} ", PRODUCT_NAME)) {
            return Err("wrong_product".to_string());
        }

        if let Some(expires_at) = &self.expires_at {
            let expires = DateTime::parse_from_rfc3339(expires_at)
                .map_err(|_| "invalid_license_file".to_string())?
                .with_timezone(&Utc);
            if Utc::now() > expires {
                return Err("expired".to_string());
            }
        }

        Ok(())
    }
}

/// Reads and validates the installed license file. Any missing or bad file is
/// reported as blocked, never as an error, so the first-run screen can explain
/// exactly what is wrong.
pub fn load_status(path: &Path) -> LicenseStatus {
    if !path.is_file() {
        return LicenseStatus::blocked("missing_license_file");
    }

    match verify_license_file(path) {
        Ok(license) => match license.validate_for_app() {
            Ok(()) => LicenseStatus::active(&license),
            Err(reason) => LicenseStatus::blocked(&reason),
        },
        Err(reason) => LicenseStatus::blocked(&reason),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // Signed by the reference Dahgan test key. Kept byte for byte from the
    // shared engine test vector so this test proves the Rust verifier matches
    // the PHP and Python signers.
    const TEST_PUBLIC_KEY: &str = "EwlM1wsinV6dWMY2NJCcfcZO6mJFVkq/VnGpXldNOjQ=";
    const TEST_LICENSE: &str = r#"{"license_id": "test-vector-v2-0001", "account_public_id": "DGN-KGUB6-SUQTF", "customer_email": "test@dahgan.com", "product": "VELORA", "edition": "lifetime", "purchase_date": "2026-07-25T00:00:00Z", "issue_date": "2026-07-25T00:00:00Z", "version": 1, "allowed_activations": 2, "expires_at": null, "features": ["core", "cloud_sync_off"], "signature": "WASAsdSqyXB/7moK5aoH1yyq2Z+PLemMT2d0H8KxuJ/MLEcvUNtf1yTdoObz0HD4JHydMKm2kvxBvpmtBKaxCA==", "protected_payloads": {"core-engine-params": "oJQpi+7KNlGsoC0p2/FxcYz1Wxg40CbpH12iyOvJ1a4xsqNTb9/f"}}"#;

    #[test]
    fn verifies_reference_license() {
        let license = verify_license_with_key(TEST_LICENSE, TEST_PUBLIC_KEY).expect("valid license");
        assert_eq!(license.product, "VELORA");
        assert_eq!(license.account_public_id, "DGN-KGUB6-SUQTF");
        assert_eq!(license.customer_email.as_deref(), Some("test@dahgan.com"));
    }

    #[test]
    fn rejects_tampered_field() {
        let tampered = TEST_LICENSE.replace("\"allowed_activations\": 2", "\"allowed_activations\": 999");
        assert!(verify_license_with_key(&tampered, TEST_PUBLIC_KEY).is_err());
    }

    #[test]
    fn rejects_wrong_public_key() {
        let wrong = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
        assert!(verify_license_with_key(TEST_LICENSE, wrong).is_err());
    }

    #[test]
    fn rejects_wrong_product() {
        let license = verify_license_with_key(TEST_LICENSE, TEST_PUBLIC_KEY).unwrap();
        assert_eq!(license.validate_for_app(), Err("wrong_product".to_string()));
    }

    #[test]
    fn accepts_mithrad_product() {
        let mut license = verify_license_with_key(TEST_LICENSE, TEST_PUBLIC_KEY).unwrap();
        license.product = "MITHRAD".to_string();
        assert!(license.validate_for_app().is_ok());
    }

    #[test]
    fn rejects_expired_license() {
        let mut license = verify_license_with_key(TEST_LICENSE, TEST_PUBLIC_KEY).unwrap();
        license.product = "MITHRAD".to_string();
        license.expires_at = Some("2000-01-01T00:00:00Z".to_string());
        assert_eq!(license.validate_for_app(), Err("expired".to_string()));
    }

    #[test]
    fn accepts_future_expiry() {
        let mut license = verify_license_with_key(TEST_LICENSE, TEST_PUBLIC_KEY).unwrap();
        license.product = "MITHRAD".to_string();
        license.expires_at = Some("2999-01-01T00:00:00Z".to_string());
        assert!(license.validate_for_app().is_ok());
    }

    // Signed by the shipping Dahgan host key, with product MITHRAD. The same
    // document is delivered as mithrad-test-license.json.
    const TEST_MITHRAD_LICENSE: &str = r#"{"license_id":"f0abdc43-e8ec-4119-ad6e-d05a7c749bf1","account_public_id":"DGN-MTHRD-TEST0","customer_email":null,"product":"MITHRAD","edition":"personal","purchase_date":"2026-11-19T21:33:48Z","issue_date":"2026-11-19T21:33:48Z","version":1,"allowed_activations":1,"expires_at":null,"features":[],"signature":"qw5y2HNqKSPcW46RZ2wCDVP+hmmvqx5i6YRwUctG4yxR6e2P9vP3ARqzi/jBmReAswWJDS48MYyDanF69W3QBA=="}"#;

    #[test]
    fn verifies_shipping_test_license() {
        let license =
            verify_license_with_key(TEST_MITHRAD_LICENSE, PUBLIC_KEY_B64).expect("valid test license");
        assert_eq!(license.product, "MITHRAD");
        license.validate_for_app().expect("valid for Mithrad and not expired");
    }

    #[test]
    fn rejects_tampered_shipping_test_license() {
        let tampered = TEST_MITHRAD_LICENSE.replace("DGN-MTHRD-TEST0", "DGN-HACKD-TEST0");
        assert!(verify_license_with_key(&tampered, PUBLIC_KEY_B64).is_err());
    }

    #[test]
    fn missing_file_is_blocked() {
        let status = load_status(Path::new("definitely-not-a-license-file.json"));
        assert!(!status.licensed);
        assert_eq!(status.reason.as_deref(), Some("missing_license_file"));
    }
}
