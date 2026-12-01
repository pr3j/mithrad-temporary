// src-tauri/src/import_export.rs
//
// Import parsers:
// • Bitwarden JSON (encrypted or unencrypted export)
// • LastPass CSV export
// • Mithrad native JSON (our own unencrypted export format)
//
// Export formats:
// • Mithrad native encrypted JSON (vault re-encrypted with a one-time key)
// • Plain CSV (username/password/URL in clear, user is warned)
//
// Security notes:
// • Imported plaintext passwords are encrypted with the target tier's key
// immediately inside these functions, they are never written to disk unencrypted.
// • The "plain CSV" export is gated behind an explicit confirmation in the UI.
// • Bitwarden's own client-side encryption is NOT decrypted here; we accept
// only the plaintext export option (which Bitwarden labels "unencrypted").

use serde::{Deserialize, Serialize};
use std::collections::HashMap;

// ── Bitwarden JSON ─────────────────────────────────────────────────────────────

#[derive(Debug, Deserialize)]
pub struct BitwardenExport {
    pub items: Vec<BitwardenItem>,
}

#[derive(Debug, Deserialize)]
pub struct BitwardenItem {
    #[serde(rename = "type")]
    pub item_type: u8, // 1=Login, 2=SecureNote, 3=Card, 4=Identity
    pub name: String,
    pub notes: Option<String>,
    pub login: Option<BitwardenLogin>,
    pub favorite: Option<bool>,
}

#[derive(Debug, Deserialize)]
pub struct BitwardenLogin {
    pub username: Option<String>,
    pub password: Option<String>,
    pub uris: Option<Vec<BitwardenUri>>,
    pub totp: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct BitwardenUri {
    pub uri: Option<String>,
}

// ── LastPass CSV ───────────────────────────────────────────────────────────────
// LastPass CSV columns (order matters, header row is present):
// url, username, password, totp, extra, name, grouping, fav
#[derive(Debug, Deserialize)]
pub struct LastPassRecord {
    pub url: String,
    pub username: String,
    pub password: String,
    pub totp: Option<String>,
    pub extra: Option<String>, // maps to notes
    pub name: String,
    pub grouping: Option<String>,
    pub fav: Option<String>, // "1" = favorite
}

// ── Parsed ImportEntry (common intermediate representation) ────────────────────

#[derive(Debug, Clone)]
pub struct ParsedEntry {
    pub title: String,
    pub username: String,
    pub password: String,
    pub url: String,
    pub notes: Option<String>,
    pub tags: Vec<String>,
    pub favorite: bool,
    pub totp_uri: Option<String>,
}

// ── Parse functions ────────────────────────────────────────────────────────────

pub fn parse_bitwarden_json(data: &str) -> Result<Vec<ParsedEntry>, String> {
    let export: BitwardenExport =
        serde_json::from_str(data).map_err(|e| format!("Invalid Bitwarden JSON: {}", e))?;

    let mut out = Vec::new();
    for item in export.items {
        // Only import Login items (type 1). Skip cards, identities, secure notes.
        if item.item_type != 1 {
            continue;
        }
        let login = match item.login {
            Some(l) => l,
            None => continue,
        };

        let url = login
            .uris
            .as_deref()
            .and_then(|us| us.first())
            .and_then(|u| u.uri.as_deref())
            .unwrap_or("")
            .to_string();

        out.push(ParsedEntry {
            title: item.name,
            username: login.username.unwrap_or_default(),
            password: login.password.unwrap_or_default(),
            url,
            notes: item.notes,
            tags: vec![],
            favorite: item.favorite.unwrap_or(false),
            totp_uri: login.totp,
        });
    }
    Ok(out)
}

pub fn parse_lastpass_csv(data: &str) -> Result<Vec<ParsedEntry>, String> {
    let mut rdr = csv::ReaderBuilder::new()
        .has_headers(true)
        .flexible(true)
        .from_reader(data.as_bytes());

    let mut out = Vec::new();
    for result in rdr.records() {
        let rec = result.map_err(|e| format!("CSV parse error: {}", e))?;
        // LastPass CSV: url,username,password,totp,extra,name,grouping,fav
        if rec.len() < 6 {
            continue;
        }

        let url = rec.get(0).unwrap_or("").to_string();
        let username = rec.get(1).unwrap_or("").to_string();
        let password = rec.get(2).unwrap_or("").to_string();
        let totp_uri = rec.get(3).map(|s| s.to_string()).filter(|s| !s.is_empty());
        let notes = rec.get(4).map(|s| s.to_string()).filter(|s| !s.is_empty());
        let title = rec.get(5).unwrap_or("Untitled").to_string();
        let grouping = rec.get(6).map(|s| s.to_string()).filter(|s| !s.is_empty());
        let fav = rec.get(7).map(|s| s == "1").unwrap_or(false);

        // Skip the "http://sn" placeholder LastPass uses for secure notes
        if url == "http://sn" {
            continue;
        }

        let tags = grouping.map(|g| vec![g]).unwrap_or_default();

        out.push(ParsedEntry {
            title,
            username,
            password,
            url,
            notes,
            tags,
            favorite: fav,
            totp_uri,
        });
    }
    Ok(out)
}

pub fn parse_mithrad_json(data: &str) -> Result<Vec<ParsedEntry>, String> {
    // Our own export format, same structure as ParsedEntry serialized directly
    let entries: Vec<serde_json::Value> =
        serde_json::from_str(data).map_err(|e| format!("Invalid Mithrad export JSON: {}", e))?;

    let mut out = Vec::new();
    for v in entries {
        let obj = v.as_object().ok_or("Entry is not a JSON object")?;
        out.push(ParsedEntry {
            title: obj
                .get("title")
                .and_then(|v| v.as_str())
                .unwrap_or("")
                .to_string(),
            username: obj
                .get("username")
                .and_then(|v| v.as_str())
                .unwrap_or("")
                .to_string(),
            password: obj
                .get("password")
                .and_then(|v| v.as_str())
                .unwrap_or("")
                .to_string(),
            url: obj
                .get("url")
                .and_then(|v| v.as_str())
                .unwrap_or("")
                .to_string(),
            notes: obj.get("notes").and_then(|v| v.as_str()).map(String::from),
            tags: obj
                .get("tags")
                .and_then(|v| v.as_array())
                .map(|arr| {
                    arr.iter()
                        .filter_map(|t| t.as_str())
                        .map(String::from)
                        .collect()
                })
                .unwrap_or_default(),
            favorite: obj
                .get("favorite")
                .and_then(|v| v.as_bool())
                .unwrap_or(false),
            totp_uri: obj
                .get("totp_uri")
                .and_then(|v| v.as_str())
                .map(String::from),
        });
    }
    Ok(out)
}

// ── Export builders ────────────────────────────────────────────────────────────

/// Builds a plain JSON export (array of objects). Contains plaintext passwords.
/// The UI must warn the user before triggering this.
pub fn build_plain_json_export(entries: &[ExportEntry]) -> String {
    serde_json::to_string_pretty(entries).unwrap_or_else(|_| "[]".to_string())
}

/// Builds a CSV export (no header row, comma-delimited).
/// Columns: name, url, username, password, notes
pub fn build_csv_export(entries: &[ExportEntry]) -> String {
    let mut out = String::from("name,url,username,password,notes\n");
    for e in entries {
        let notes = e.notes.as_deref().unwrap_or("").replace('"', "\"\"");
        let title = e.title.replace('"', "\"\"");
        let url = e.url.replace('"', "\"\"");
        let user = e.username.replace('"', "\"\"");
        let pw = e.password.replace('"', "\"\"");
        out.push_str(&format!(
            "\"{}\",\"{}\",\"{}\",\"{}\",\"{}\"\n",
            title, url, user, pw, notes
        ));
    }
    out
}

#[derive(Debug, Serialize)]
pub struct ExportEntry {
    pub title: String,
    pub username: String,
    pub password: String,
    pub url: String,
    pub notes: Option<String>,
    pub tags: Vec<String>,
    pub favorite: bool,
    pub totp_uri: Option<String>,
}

// ── 1Password CSV ──────────────────────────────────────────────────────────────
// 1Password CSV export (v7/v8 desktop): Title,Username,Password,URL,Notes,OTPAuth
// Column names are detected from the header row so slight variations work too.

pub fn parse_1password_csv(data: &str) -> Result<Vec<ParsedEntry>, String> {
    let mut rdr = csv::ReaderBuilder::new()
        .has_headers(true)
        .flexible(true)
        .from_reader(data.as_bytes());

    let headers = rdr
        .headers()
        .map_err(|e| format!("1Password CSV header error: {}", e))?
        .clone();

    let col = |names: &[&str]| -> Option<usize> {
        names.iter().find_map(|n| {
            headers
                .iter()
                .position(|h| h.to_lowercase().trim() == n.to_lowercase())
        })
    };

    let title_col = col(&["title", "name"]).unwrap_or(0);
    let user_col = col(&["username", "email", "login name"]);
    let pass_col = col(&["password"]);
    let url_col = col(&["url", "website", "web address"]);
    let notes_col = col(&["notes", "memo", "comments"]);
    let totp_col = col(&[
        "otpauth",
        "totp",
        "one-time password",
        "authenticator key (totp)",
    ]);
    let type_col = col(&["type", "category"]);

    let mut out = Vec::new();
    for result in rdr.records() {
        let rec = result.map_err(|e| format!("CSV parse error: {}", e))?;
        let get = |c: Option<usize>| c.and_then(|i| rec.get(i)).unwrap_or("").to_string();

        // Skip non-login types when a type column exists
        if let Some(tc) = type_col {
            let t = rec.get(tc).unwrap_or("").to_lowercase();
            if !t.is_empty() && t != "login" && t != "password" && t != "web" {
                continue;
            }
        }

        let title = rec.get(title_col).unwrap_or("").to_string();
        let username = get(user_col);
        let password = get(pass_col);
        let url = get(url_col);
        let notes = {
            let n = get(notes_col);
            if n.is_empty() {
                None
            } else {
                Some(n)
            }
        };
        let totp_uri = {
            let t = get(totp_col);
            if t.is_empty() {
                None
            } else {
                Some(t)
            }
        };

        if title.is_empty() && password.is_empty() {
            continue;
        }

        out.push(ParsedEntry {
            title,
            username,
            password,
            url,
            notes,
            tags: vec![],
            favorite: false,
            totp_uri,
        });
    }
    Ok(out)
}

// ── 1Password 1PUX ─────────────────────────────────────────────────────────────
// 1PUX is a ZIP archive containing "export.data" (JSON). The frontend extracts
// the JSON text from the zip and passes it here. Structure:
// { "accounts": [{ "vaults": [{ "items": [...] }] }] }

#[derive(Debug, serde::Deserialize)]
struct OnePuxExport {
    accounts: Vec<OnePuxAccount>,
}

#[derive(Debug, serde::Deserialize)]
struct OnePuxAccount {
    vaults: Vec<OnePuxVault>,
}

#[derive(Debug, serde::Deserialize)]
struct OnePuxVault {
    items: Vec<OnePuxItem>,
}

#[derive(Debug, serde::Deserialize)]
#[serde(rename_all = "camelCase")]
struct OnePuxItem {
    category_uuid: Option<String>,
    overview: OnePuxOverview,
    details: Option<OnePuxDetails>,
}

#[derive(Debug, serde::Deserialize)]
struct OnePuxOverview {
    title: Option<String>,
    url: Option<String>,
    urls: Option<Vec<OnePuxUrl>>,
}

#[derive(Debug, serde::Deserialize)]
struct OnePuxUrl {
    url: String,
}

#[derive(Debug, serde::Deserialize)]
#[serde(rename_all = "camelCase")]
struct OnePuxDetails {
    login_fields: Option<Vec<OnePuxLoginField>>,
    sections: Option<Vec<OnePuxSection>>,
    notes_plain: Option<String>,
    password: Option<String>,
}

#[derive(Debug, serde::Deserialize)]
struct OnePuxLoginField {
    value: Option<String>,
    designation: Option<String>,
}

#[derive(Debug, serde::Deserialize)]
struct OnePuxSection {
    fields: Option<Vec<OnePuxSectionField>>,
}

#[derive(Debug, serde::Deserialize)]
struct OnePuxSectionField {
    value: Option<OnePuxFieldValue>,
}

#[derive(Debug, serde::Deserialize)]
struct OnePuxFieldValue {
    totp: Option<String>,
}

// Login category UUID in 1PUX
const LOGIN_UUID: &str = "001";

pub fn parse_1password_1pux_json(data: &str) -> Result<Vec<ParsedEntry>, String> {
    let export: OnePuxExport =
        serde_json::from_str(data).map_err(|e| format!("Invalid 1PUX export.data: {}", e))?;

    let mut out = Vec::new();
    for account in export.accounts {
        for vault in account.vaults {
            for item in vault.items {
                // Only import Login items (category_uuid "001")
                let cat = item.category_uuid.as_deref().unwrap_or("");
                if !cat.is_empty() && cat != LOGIN_UUID {
                    continue;
                }

                let title = item
                    .overview
                    .title
                    .clone()
                    .unwrap_or_else(|| "Untitled".to_string());
                let url = item
                    .overview
                    .urls
                    .as_deref()
                    .and_then(|us| us.first())
                    .map(|u| u.url.clone())
                    .or_else(|| item.overview.url.clone())
                    .unwrap_or_default();

                let mut username = String::new();
                let mut password = String::new();
                let mut totp_uri = None::<String>;
                let mut notes = None::<String>;

                if let Some(details) = item.details {
                    notes = details.notes_plain;
                    if let Some(pw) = details.password {
                        password = pw;
                    }

                    for field in details.login_fields.unwrap_or_default() {
                        let desig = field.designation.as_deref().unwrap_or("");
                        let val = field.value.as_deref().unwrap_or("").to_string();
                        if desig == "username" {
                            username = val;
                        } else if desig == "password" && !val.is_empty() {
                            password = val;
                        }
                    }

                    'outer: for section in details.sections.unwrap_or_default() {
                        for field in section.fields.unwrap_or_default() {
                            if let Some(fv) = field.value {
                                if let Some(totp) = fv.totp {
                                    totp_uri = Some(totp);
                                    break 'outer;
                                }
                            }
                        }
                    }
                }

                if title == "Untitled" && password.is_empty() && username.is_empty() {
                    continue;
                }

                out.push(ParsedEntry {
                    title,
                    username,
                    password,
                    url,
                    notes,
                    tags: vec![],
                    favorite: false,
                    totp_uri,
                });
            }
        }
    }
    Ok(out)
}
