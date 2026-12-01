// src-tauri/src/sync/dart_time.rs
//
// chrono's default DateTime<Utc> serde serialization produces a
// "+00:00" suffix ("2026-08-24T13:45:30.123+00:00"); Dart's
// DateTime.toIso8601String() always produces a bare "Z"
// ("2026-08-24T13:45:30.123Z"). Every timestamp that crosses the wire
// or enters QueueItem::signable_bytes() must use this module instead of
// chrono's default derive -- a format mismatch here wouldn't just look
// wrong, it would silently change the exact bytes an admin's signature
// covers, breaking cross-platform verification without any obvious
// error at the point of failure. Verified against real Dart-shaped
// strings (matching format, zero-millisecond padding, and round-trip
// through parsing) in an isolated scratch crate before being used here.

use chrono::{DateTime, SecondsFormat, Utc};
use serde::{Deserialize, Deserializer, Serialize, Serializer};

pub fn to_dart_iso8601(dt: DateTime<Utc>) -> String {
    dt.to_rfc3339_opts(SecondsFormat::Millis, true) // true = "Z", not "+00:00"
}

pub fn from_dart_iso8601(s: &str) -> Option<DateTime<Utc>> {
    DateTime::parse_from_rfc3339(s)
        .ok()
        .map(|dt| dt.with_timezone(&Utc))
}

/// `#[serde(with = "crate::sync::dart_time::serde_dart_time")]` on any
/// `DateTime<Utc>` field that is serialized to JSON and either sent over
/// the wire or fed into signable_bytes().
pub mod serde_dart_time {
    use super::*;

    pub fn serialize<S: Serializer>(dt: &DateTime<Utc>, s: S) -> Result<S::Ok, S::Error> {
        s.serialize_str(&to_dart_iso8601(*dt))
    }

    pub fn deserialize<'de, D: Deserializer<'de>>(d: D) -> Result<DateTime<Utc>, D::Error> {
        let s = String::deserialize(d)?;
        from_dart_iso8601(&s).ok_or_else(|| serde::de::Error::custom("invalid ISO8601 timestamp"))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn matches_dart_toiso8601string_format_exactly() {
        let dt = from_dart_iso8601("2026-08-24T13:45:30.123Z").unwrap();
        assert_eq!(to_dart_iso8601(dt), "2026-08-24T13:45:30.123Z");
    }

    #[test]
    fn zero_milliseconds_still_prints_three_digits_like_dart() {
        let dt = from_dart_iso8601("2026-08-24T00:00:00.000Z").unwrap();
        assert_eq!(to_dart_iso8601(dt), "2026-08-24T00:00:00.000Z");
    }
}
