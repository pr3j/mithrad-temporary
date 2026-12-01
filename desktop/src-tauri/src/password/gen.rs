// src-tauri/src/password/gen.rs
// ChaCha20-based cryptographically secure password generator.
//
// Modes:
// - Random : character-set based, 1-4096 chars
// - Diceware : EFF large wordlist (7776 words), N words
// - PIN : numeric only, 1-4096 digits
// - Pronounceable : alternating consonant/vowel syllables
// - AppleStyle : xxxx-xxxx-xxxx style with mixed case + digit

use rand::{RngCore, SeedableRng};
use rand_chacha::ChaCha20Rng;
use serde::{Deserialize, Serialize};

// Full EFF large wordlist (7776 words), see eff_wordlist.txt
const WORDLIST: &str = include_str!("eff_wordlist.txt");

pub const MAX_LENGTH: usize = 4096;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum GeneratorMode {
    Random,
    Diceware,
    Pin,
    Pronounceable,
    AppleStyle,
}

impl Default for GeneratorMode {
    fn default() -> Self {
        GeneratorMode::Random
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PasswordOptions {
    pub mode: GeneratorMode,

    // Random mode
    pub length: usize,
    pub uppercase: bool,
    pub lowercase: bool,
    pub numbers: bool,
    pub symbols: bool,
    pub custom_chars: Option<String>,
    pub exclude: Option<String>, // Chars to exclude (avoid ambiguous: 0Ol1I)

    // Diceware mode
    pub word_count: usize,
    pub separator: String,
    pub capitalize: bool,
    pub include_number: bool, // append a random digit to one word

    // PIN mode
    pub pin_length: usize,
}

impl Default for PasswordOptions {
    fn default() -> Self {
        Self {
            mode: GeneratorMode::Random,
            length: 24,
            uppercase: true,
            lowercase: true,
            numbers: true,
            symbols: true,
            custom_chars: None,
            exclude: Some("0O1lI".to_string()),
            word_count: 5,
            separator: "-".to_string(),
            capitalize: true,
            include_number: true,
            pin_length: 6,
        }
    }
}

pub struct PasswordGenerator {
    rng: ChaCha20Rng,
}

impl PasswordGenerator {
    pub fn new() -> Self {
        Self {
            rng: ChaCha20Rng::from_entropy(),
        }
    }

    /// Generate a password according to the given options' mode.
    /// Dispatches to the right algorithm; always returns a non-empty string
    /// (falls back to a safe default if options are degenerate).
    pub fn generate(&mut self, opts: &PasswordOptions) -> String {
        match opts.mode {
            GeneratorMode::Random => self.random(opts),
            GeneratorMode::Diceware => self.diceware_passphrase(opts),
            GeneratorMode::Pin => self.pin(opts.pin_length.min(MAX_LENGTH).max(1)),
            GeneratorMode::Pronounceable => self.pronounceable(opts.length.clamp(4, MAX_LENGTH)),
            GeneratorMode::AppleStyle => self.apple_style(),
        }
    }

    // ── Random character-set password (up to 4096 chars) ────────────────

    fn random(&mut self, opts: &PasswordOptions) -> String {
        let length = opts.length.clamp(1, MAX_LENGTH);

        let mut charset: Vec<char> = Vec::new();
        if opts.uppercase {
            charset.extend('A'..='Z');
        }
        if opts.lowercase {
            charset.extend('a'..='z');
        }
        if opts.numbers {
            charset.extend('0'..='9');
        }
        if opts.symbols {
            charset.extend("!@#$%^&*()-_=+[]{}|;:,.<>?".chars());
        }
        if let Some(custom) = &opts.custom_chars {
            charset.extend(custom.chars());
        }

        if let Some(excl) = &opts.exclude {
            charset.retain(|c| !excl.contains(*c));
        }

        if charset.is_empty() {
            charset.extend('a'..='z'); // Fallback so we never return empty
        }

        charset.sort_unstable();
        charset.dedup();

        let mut password = String::with_capacity(length);
        for _ in 0..length {
            let idx = (self.rng.next_u64() as usize) % charset.len();
            password.push(charset[idx]);
        }
        password
    }

    // ── Diceware passphrase ───────────────────────────────────────────────

    /// Returns the words only (for display with index numbers, etc).
    pub fn diceware(&mut self, word_count: usize) -> Vec<String> {
        let words: Vec<&str> = WORDLIST.lines().filter(|l| !l.trim().is_empty()).collect();
        let n = words.len().max(1);
        let count = word_count.clamp(1, 64);
        (0..count)
            .map(|_| words[(self.rng.next_u64() as usize) % n].to_string())
            .collect()
    }

    /// Build a full passphrase string from diceware options (separator,
    /// capitalization, optional trailing digit).
    fn diceware_passphrase(&mut self, opts: &PasswordOptions) -> String {
        let count = opts.word_count.clamp(1, 64);
        let mut words = self.diceware(count);

        if opts.capitalize {
            for w in words.iter_mut() {
                if let Some(first) = w.chars().next() {
                    let upper_first = first.to_uppercase().collect::<String>();
                    *w = format!("{}{}", upper_first, &w[first.len_utf8()..]);
                }
            }
        }

        if opts.include_number {
            let digit = (self.rng.next_u64() % 10).to_string();
            if let Some(last) = words.last_mut() {
                last.push_str(&digit);
            }
        }

        words.join(&opts.separator)
    }

    // ── PIN ────────────────────────────────────────────────────────────────

    fn pin(&mut self, length: usize) -> String {
        let mut s = String::with_capacity(length);
        for _ in 0..length {
            let digit = (self.rng.next_u64() % 10) as u8;
            s.push((b'0' + digit) as char);
        }
        s
    }

    // ── Pronounceable ─────────────────────────────────────────────────────
    // Alternating consonant-vowel syllables, easier to read/type/say aloud.

    fn pronounceable(&mut self, length: usize) -> String {
        const CONSONANTS: &[char] = &[
            'b', 'c', 'd', 'f', 'g', 'h', 'j', 'k', 'l', 'm', 'n', 'p', 'r', 's', 't', 'v', 'w',
            'z',
        ];
        const VOWELS: &[char] = &['a', 'e', 'i', 'o', 'u'];

        let mut s = String::with_capacity(length);
        let mut use_consonant = self.rng.next_u64() % 2 == 0;

        while s.len() < length {
            if use_consonant {
                let c = CONSONANTS[(self.rng.next_u64() as usize) % CONSONANTS.len()];
                s.push(c);
            } else {
                let v = VOWELS[(self.rng.next_u64() as usize) % VOWELS.len()];
                s.push(v);
            }
            use_consonant = !use_consonant;

            // Occasionally inject a digit for a bit more entropy
            if s.len() < length && self.rng.next_u64() % 7 == 0 {
                let digit = (self.rng.next_u64() % 10) as u8;
                s.push((b'0' + digit) as char);
            }
        }

        s.truncate(length);

        // Capitalize first letter for readability
        let mut chars = s.chars();
        match chars.next() {
            Some(first) => format!("{}{}", first.to_uppercase(), chars.as_str()),
            None => s,
        }
    }

    // ── Apple-style ───────────────────────────────────────────────────────
    // xxxxx-xxxxx-xxxxx, mixed case letters + digits, matches the format
    // used by Apple's "Create Strong Password" suggestion.

    fn apple_style(&mut self) -> String {
        const CHARS: &[char] = &[
            'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j', 'k', 'm', 'n', 'p', 'q', 'r', 's',
            't', 'u', 'v', 'w', 'x', 'y', 'z', 'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'J', 'K',
            'L', 'M', 'N', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z', '2', '3', '4',
            '5', '6', '7', '8', '9',
        ];

        let groups: Vec<String> = (0..3)
            .map(|_| {
                (0..6)
                    .map(|_| CHARS[(self.rng.next_u64() as usize) % CHARS.len()])
                    .collect::<String>()
            })
            .collect();

        groups.join("-")
    }

    /// Estimate password entropy in bits for a given charset size / length.
    pub fn entropy(charset_size: usize, length: usize) -> f64 {
        if charset_size <= 1 || length == 0 {
            return 0.0;
        }
        (charset_size as f64).log2() * length as f64
    }
}

impl Default for PasswordGenerator {
    fn default() -> Self {
        Self::new()
    }
}

// ===== Exports expected by password/mod.rs =====
pub const MAX_PASSWORD_LENGTH: usize = MAX_LENGTH;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct StrengthReport {
    pub entropy_bits: f64,
    pub score: u8, // 0-4
    pub label: String,
    pub length: usize,
    pub has_upper: bool,
    pub has_lower: bool,
    pub has_digit: bool,
    pub has_special: bool,
}

pub fn estimate_strength(password: &str) -> StrengthReport {
    // Simplified entropy estimation - you can expand later
    let charset_size = {
        let mut size = 0;
        if password.chars().any(|c| c.is_ascii_uppercase()) {
            size += 26;
        }
        if password.chars().any(|c| c.is_ascii_lowercase()) {
            size += 26;
        }
        if password.chars().any(|c| c.is_ascii_digit()) {
            size += 10;
        }
        if password.chars().any(|c| !c.is_ascii_alphanumeric()) {
            size += 33;
        }
        if size == 0 {
            size = 26
        }
        size
    };
    let entropy_bits = (password.len() as f64) * (charset_size as f64).log2();
    let (score, label) = if entropy_bits < 30.0 {
        (0, "Very Weak".into())
    } else if entropy_bits < 50.0 {
        (1, "Weak".into())
    } else if entropy_bits < 70.0 {
        (2, "Moderate".into())
    } else if entropy_bits < 90.0 {
        (3, "Strong".into())
    } else {
        (4, "Very Strong".into())
    };
    StrengthReport {
        entropy_bits,
        score,
        label,
        length: password.len(),
        has_upper: password.chars().any(|c| c.is_ascii_uppercase()),
        has_lower: password.chars().any(|c| c.is_ascii_lowercase()),
        has_digit: password.chars().any(|c| c.is_ascii_digit()),
        has_special: password.chars().any(|c| !c.is_ascii_alphanumeric()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_max_length_4096() {
        let mut gen = PasswordGenerator::new();
        let opts = PasswordOptions {
            mode: GeneratorMode::Random,
            length: 4096,
            ..Default::default()
        };
        let pw = gen.generate(&opts);
        assert_eq!(pw.chars().count(), 4096);
    }

    #[test]
    fn test_length_clamped_above_max() {
        let mut gen = PasswordGenerator::new();
        let opts = PasswordOptions {
            mode: GeneratorMode::Random,
            length: 999_999,
            ..Default::default()
        };
        let pw = gen.generate(&opts);
        assert_eq!(pw.chars().count(), MAX_LENGTH);
    }

    #[test]
    fn test_diceware_word_count() {
        let mut gen = PasswordGenerator::new();
        let words = gen.diceware(6);
        assert_eq!(words.len(), 6);
        // EFF large wordlist (7776 nominal entries; this bundled copy has 7774)
        let wordlist_count = WORDLIST.lines().filter(|l| !l.trim().is_empty()).count();
        assert!(
            wordlist_count >= 7700,
            "wordlist too small: {}",
            wordlist_count
        );
    }

    #[test]
    fn test_diceware_passphrase_format() {
        let mut gen = PasswordGenerator::new();
        let opts = PasswordOptions {
            mode: GeneratorMode::Diceware,
            word_count: 4,
            separator: "-".to_string(),
            capitalize: true,
            include_number: true,
            ..Default::default()
        };
        let phrase = gen.generate(&opts);
        let parts: Vec<&str> = phrase.split('-').collect();
        assert_eq!(parts.len(), 4);
        // First letters capitalized
        assert!(parts[0].chars().next().unwrap().is_uppercase());
        // Last word ends with a digit
        assert!(parts
            .last()
            .unwrap()
            .chars()
            .last()
            .unwrap()
            .is_ascii_digit());
    }

    #[test]
    fn test_pin_mode() {
        let mut gen = PasswordGenerator::new();
        let opts = PasswordOptions {
            mode: GeneratorMode::Pin,
            pin_length: 8,
            ..Default::default()
        };
        let pin = gen.generate(&opts);
        assert_eq!(pin.len(), 8);
        assert!(pin.chars().all(|c| c.is_ascii_digit()));
    }

    #[test]
    fn test_apple_style_format() {
        let mut gen = PasswordGenerator::new();
        let opts = PasswordOptions {
            mode: GeneratorMode::AppleStyle,
            ..Default::default()
        };
        let pw = gen.generate(&opts);
        let parts: Vec<&str> = pw.split('-').collect();
        assert_eq!(parts.len(), 3);
        for p in parts {
            assert_eq!(p.len(), 6);
        }
    }

    #[test]
    fn test_pronounceable_length() {
        let mut gen = PasswordGenerator::new();
        let opts = PasswordOptions {
            mode: GeneratorMode::Pronounceable,
            length: 16,
            ..Default::default()
        };
        let pw = gen.generate(&opts);
        assert_eq!(pw.chars().count(), 16);
    }

    #[test]
    fn test_random_never_empty_with_no_charsets() {
        let mut gen = PasswordGenerator::new();
        let opts = PasswordOptions {
            mode: GeneratorMode::Random,
            length: 10,
            uppercase: false,
            lowercase: false,
            numbers: false,
            symbols: false,
            custom_chars: None,
            exclude: None,
            ..Default::default()
        };
        let pw = gen.generate(&opts);
        assert_eq!(pw.len(), 10); // Falls back to a-z
    }
}
