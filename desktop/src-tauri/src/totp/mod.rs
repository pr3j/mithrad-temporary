// src-tauri/src/totp/mod.rs
// OTP generation: standard RFC 6238 TOTP, plus Steam Guard, Yandex, and mOTP.

use anyhow::{anyhow, Result};
use base32::Alphabet;
use hmac::{Hmac, Mac};
use md5::Md5;
use sha1::Sha1;
use sha2::{Digest, Sha256, Sha512};
use std::time::{SystemTime, UNIX_EPOCH};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TotpAlgorithm {
    Sha1,
    Sha256,
    Sha512,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum OtpType {
    Totp,
    Steam,
    Yandex,
    Motp,
}

const STEAM_CHARS: &[u8] = b"23456789BCDFGHJKMNPQRTVWXY";

#[derive(Debug, Clone)]
pub struct TotpConfig {
    pub secret: Vec<u8>, // Raw decoded secret
    pub digits: u32,     // Usually 6 (Steam always 5)
    pub period: u64,     // Usually 30 seconds (mOTP often 10)
    pub algorithm: TotpAlgorithm,
    pub otp_type: OtpType,
    pub time_offset: i64, // Drift correction, in seconds
    /// Required for mOTP and Yandex. Empty otherwise.
    pub pin: String,
}

fn hmac_sha1(key: &[u8], msg: &[u8]) -> Result<Vec<u8>> {
    let mut mac =
        Hmac::<Sha1>::new_from_slice(key).map_err(|e| anyhow!("HMAC SHA1 error: {}", e))?;
    mac.update(msg);
    Ok(mac.finalize().into_bytes().to_vec())
}

fn hmac_sha256(key: &[u8], msg: &[u8]) -> Result<Vec<u8>> {
    let mut mac =
        Hmac::<Sha256>::new_from_slice(key).map_err(|e| anyhow!("HMAC SHA256 error: {}", e))?;
    mac.update(msg);
    Ok(mac.finalize().into_bytes().to_vec())
}

fn hmac_sha512(key: &[u8], msg: &[u8]) -> Result<Vec<u8>> {
    let mut mac =
        Hmac::<Sha512>::new_from_slice(key).map_err(|e| anyhow!("HMAC SHA512 error: {}", e))?;
    mac.update(msg);
    Ok(mac.finalize().into_bytes().to_vec())
}

impl TotpConfig {
    /// Parse a base32 secret string (the kind QR codes carry).
    pub fn from_base32(
        secret_b32: &str,
        digits: u32,
        period: u64,
        algorithm: TotpAlgorithm,
    ) -> Result<Self> {
        let cleaned: String = secret_b32
            .chars()
            .filter(|c| !c.is_whitespace() && *c != '-')
            .collect::<String>()
            .to_uppercase();

        let secret = base32::decode(Alphabet::RFC4648 { padding: false }, &cleaned)
            .ok_or_else(|| anyhow!("Invalid base32 TOTP secret"))?;

        Ok(Self {
            secret,
            digits,
            period,
            algorithm,
            otp_type: OtpType::Totp,
            time_offset: 0,
            pin: String::new(),
        })
    }

    pub fn default_google(secret_b32: &str) -> Result<Self> {
        Self::from_base32(secret_b32, 6, 30, TotpAlgorithm::Sha1)
    }

    /// Steam Guard codes: 5 chars from a 26-char alphabet, 30s period, SHA1.
    pub fn steam(secret_b32: &str) -> Result<Self> {
        let mut cfg = Self::from_base32(secret_b32, 5, 30, TotpAlgorithm::Sha1)?;
        cfg.otp_type = OtpType::Steam;
        Ok(cfg)
    }

    /// Yandex OTP: PIN-salted key derivation, 8 digits, SHA256.
    pub fn yandex(secret_b32: &str, pin: &str) -> Result<Self> {
        let mut cfg = Self::from_base32(secret_b32, 8, 30, TotpAlgorithm::Sha256)?;
        cfg.otp_type = OtpType::Yandex;
        cfg.pin = pin.to_string();
        Ok(cfg)
    }

    /// mOTP: MD5(epoch/period || secret_hex || pin)[:digits], default 10s period.
    pub fn motp(secret_b32: &str, pin: &str) -> Result<Self> {
        let mut cfg = Self::from_base32(secret_b32, 6, 10, TotpAlgorithm::Sha1)?;
        cfg.otp_type = OtpType::Motp;
        cfg.pin = pin.to_string();
        Ok(cfg)
    }

    /// Generate the current OTP code, dispatching by otp_type.
    pub fn generate_now(&self) -> Result<String> {
        let t = self.now_adjusted();
        match self.otp_type {
            OtpType::Totp => self.totp_code(t),
            OtpType::Steam => self.steam_code(t),
            OtpType::Yandex => self.yandex_code(t),
            OtpType::Motp => self.motp_code(t),
        }
    }

    /// Seconds remaining in the current window.
    pub fn seconds_remaining(&self) -> u64 {
        self.period - (self.now_adjusted() % self.period)
    }

    fn now_adjusted(&self) -> u64 {
        let now = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .expect("system clock before epoch")
            .as_secs() as i64;
        (now + self.time_offset).max(0) as u64
    }

    // ── Standard TOTP / HOTP ─────────────────────────────────────────────

    fn totp_code(&self, t: u64) -> Result<String> {
        let counter = t / self.period;
        self.hotp(counter, &self.secret, self.algorithm, self.digits)
    }

    fn hotp(&self, counter: u64, key: &[u8], algo: TotpAlgorithm, digits: u32) -> Result<String> {
        let msg = counter.to_be_bytes();
        let hash = match algo {
            TotpAlgorithm::Sha1 => hmac_sha1(key, &msg)?,
            TotpAlgorithm::Sha256 => hmac_sha256(key, &msg)?,
            TotpAlgorithm::Sha512 => hmac_sha512(key, &msg)?,
        };
        let offset = (hash[hash.len() - 1] & 0x0F) as usize;
        let code = u32::from_be_bytes([
            hash[offset] & 0x7F,
            hash[offset + 1],
            hash[offset + 2],
            hash[offset + 3],
        ]) % 10u32.pow(digits);
        Ok(format!("{:0>width$}", code, width = digits as usize))
    }

    // ── Steam Guard ──────────────────────────────────────────────────────
    // 5-character code from a 26-symbol alphabet, derived like standard TOTP
    // but with custom truncation into the Steam alphabet.

    fn steam_code(&self, t: u64) -> Result<String> {
        let counter = t / 30;
        let msg = counter.to_be_bytes();
        let hash = hmac_sha1(&self.secret, &msg)?;
        let offset = (hash[hash.len() - 1] & 0x0F) as usize;
        let mut full = u32::from_be_bytes([
            hash[offset] & 0x7F,
            hash[offset + 1],
            hash[offset + 2],
            hash[offset + 3],
        ]);
        let mut code = String::with_capacity(5);
        for _ in 0..5 {
            let idx = (full as usize) % STEAM_CHARS.len();
            code.push(STEAM_CHARS[idx] as char);
            full /= STEAM_CHARS.len() as u32;
        }
        Ok(code)
    }

    // ── Yandex OTP ───────────────────────────────────────────────────────
    // Key = SHA256(secret || pin), then standard TOTP truncation to 8 digits.

    fn yandex_code(&self, t: u64) -> Result<String> {
        let mut hasher = Sha256::new();
        hasher.update(&self.secret);
        hasher.update(self.pin.as_bytes());
        let derived_key = hasher.finalize();

        let counter = t / self.period;
        self.hotp(counter, &derived_key, TotpAlgorithm::Sha256, 8)
    }

    // ── mOTP ─────────────────────────────────────────────────────────────
    // code = MD5(epoch/period || hex(secret) || pin)[:digits] (hex digits)

    fn motp_code(&self, t: u64) -> Result<String> {
        let epoch_step = t / self.period;
        let secret_hex: String = self.secret.iter().map(|b| format!("{:02x}", b)).collect();

        let input = format!("{}{}{}", epoch_step, secret_hex, self.pin);

        let mut hasher = Md5::new();
        hasher.update(input.as_bytes());
        let digest = hasher.finalize();
        let hex: String = digest.iter().map(|b| format!("{:02x}", b)).collect();

        Ok(hex[..self.digits as usize].to_string())
    }
}

/// Parse a `otpauth://` URI (from a scanned QR code) into a TotpConfig.
/// Supports the standard `otpauth://totp/...` form plus Steam/Yandex issuer
/// detection. HOTP (counter-based) URIs are rejected.
pub fn parse_otpauth_uri(uri: &str, pin: Option<&str>) -> Result<TotpConfig> {
    let uri = uri.trim();
    if !uri.starts_with("otpauth://") {
        return Err(anyhow!("Not an otpauth:// URI"));
    }

    let after_scheme = &uri["otpauth://".len()..];
    let (otp_kind, rest) = after_scheme
        .split_once('/')
        .ok_or_else(|| anyhow!("Malformed otpauth URI"))?;

    let (_label, query) = rest.split_once('?').unwrap_or((rest, ""));

    let mut secret = String::new();
    let mut issuer = String::new();
    let mut digits: u32 = 6;
    let mut period: u64 = 30;
    let mut algorithm = TotpAlgorithm::Sha1;

    for pair in query.split('&') {
        let (k, v) = pair.split_once('=').unwrap_or((pair, ""));
        let v = urlencoding_decode(v);
        match k {
            "secret" => secret = v,
            "issuer" => issuer = v,
            "digits" => digits = v.parse().unwrap_or(6),
            "period" => period = v.parse().unwrap_or(30),
            "algorithm" => {
                algorithm = match v.to_uppercase().as_str() {
                    "SHA256" => TotpAlgorithm::Sha256,
                    "SHA512" => TotpAlgorithm::Sha512,
                    _ => TotpAlgorithm::Sha1,
                }
            }
            _ => {}
        }
    }

    if secret.is_empty() {
        return Err(anyhow!("otpauth URI missing secret parameter"));
    }

    if otp_kind.eq_ignore_ascii_case("hotp") {
        return Err(anyhow!("HOTP (counter-based) is not supported, use TOTP"));
    }

    if issuer.eq_ignore_ascii_case("steam") {
        return TotpConfig::steam(&secret);
    }

    if let Some(pin) = pin {
        if issuer.to_lowercase().contains("yandex") {
            return TotpConfig::yandex(&secret, pin);
        }
    }

    TotpConfig::from_base32(&secret, digits, period, algorithm)
}

fn urlencoding_decode(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    let mut chars = s.chars();
    while let Some(c) = chars.next() {
        if c == '%' {
            let hex: String = chars.by_ref().take(2).collect();
            if let Ok(byte) = u8::from_str_radix(&hex, 16) {
                out.push(byte as char);
                continue;
            }
            out.push('%');
            out.push_str(&hex);
        } else if c == '+' {
            out.push(' ');
        } else {
            out.push(c);
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_totp_format() {
        let config = TotpConfig::default_google("JBSWY3DPEHPK3PXP").unwrap();
        let code = config.generate_now().unwrap();
        assert_eq!(code.len(), 6);
        assert!(code.chars().all(|c| c.is_ascii_digit()));
    }

    #[test]
    fn test_steam_format() {
        let config = TotpConfig::steam("JBSWY3DPEHPK3PXP").unwrap();
        let code = config.generate_now().unwrap();
        assert_eq!(code.len(), 5);
        assert!(code.chars().all(|c| STEAM_CHARS.contains(&(c as u8))));
    }

    #[test]
    fn test_yandex_format() {
        let config = TotpConfig::yandex("JBSWY3DPEHPK3PXP", "1234").unwrap();
        let code = config.generate_now().unwrap();
        assert_eq!(code.len(), 8);
        assert!(code.chars().all(|c| c.is_ascii_digit()));
    }

    #[test]
    fn test_motp_format() {
        let config = TotpConfig::motp("JBSWY3DPEHPK3PXP", "1234").unwrap();
        let code = config.generate_now().unwrap();
        assert_eq!(code.len(), 6);
        assert!(code.chars().all(|c| c.is_ascii_hexdigit()));
    }

    #[test]
    fn test_parse_otpauth_uri() {
        let uri = "otpauth://totp/Example:alice@google.com?secret=JBSWY3DPEHPK3PXP&issuer=Example&digits=6&period=30";
        let cfg = parse_otpauth_uri(uri, None).unwrap();
        assert_eq!(cfg.digits, 6);
        assert_eq!(cfg.period, 30);
        let code = cfg.generate_now().unwrap();
        assert_eq!(code.len(), 6);
    }

    #[test]
    fn test_parse_otpauth_steam() {
        let uri = "otpauth://totp/Steam:user?secret=JBSWY3DPEHPK3PXP&issuer=Steam";
        let cfg = parse_otpauth_uri(uri, None).unwrap();
        assert_eq!(cfg.otp_type, OtpType::Steam);
        assert_eq!(cfg.generate_now().unwrap().len(), 5);
    }
}
