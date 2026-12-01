# 🔒 Mithrad

**The password manager VaultKeeper dreams of being.**

Offline · Air-gapped · Coercion-resistant · AES-256-GCM · Argon2id · Rust

---

## What makes this different

Every password manager either stores your data in someone else's cloud, or charges a subscription for the privilege. Mithrad does neither.

But it goes further than typical offline managers. Most tools assume you'll hand over your password willingly if threatened. Mithrad assumes you won't be given that choice.

---

## Security architecture

| Component | Implementation |
|-----------|----------------|
| Encryption | AES-256-GCM (authenticated, tampering detected) |
| Key derivation | Argon2id · 256MB memory · 3 iterations · 4 threads |
| Per-tier keys | Each tier has its own key: `SHA-256(master_key ‖ tier_salt)` |
| Memory safety | All keys wrapped in `Zeroizing<[u8;32]>`, wiped on drop |
| Master password | Never stored, never logged |
| Password change | Full re-encryption of every field across all tiers |
| Key backup | Shamir Secret Sharing (2-of-3 by default) |
| Backup key | 512-bit Seed B, independent of master password |
| Breach detection | HIBP k-anonymity, fully offline (SHA-1 prefix + local SQLite) |
| Clipboard | Auto-cleared after 10 seconds via arboard |
| Auto-lock | Configurable inactivity timeout; key zeroed from memory on lock |

---

### Duress word rules

The duress word is matched as a **whole word** anywhere in the unlock field (the input is split on every non-letter/digit character), which is what keeps matching feasible at Argon2id cost, one hash per word typed, not per byte substring. The rules follow directly:

| | Rule | Example |
|---|---|---|
| ✅ | Letters + digits only, one unbroken word | `d00m666` |
| ✅ | Accented / non-Latin letters | `mötörhead` |
| ❌ | Any symbol or separator | `d00m666#`, `doom-666`, `two words` |
| ❌ | A word that also appears in your real password | - every normal login would fire it |
| ❌ | Glued inside a larger word when typing | `myd00m666x` won't trigger |

Minimum length 3 characters (shorter risks accidental triggers). Symbols are still fine **in** your real password, when triggering, type the duress word separated by spaces before/after it; one adjacent separator is consumed, everything else (punctuation included) is preserved.

These rules are enforced by the backend (`DuressConfig::create` + `configure_duress_suffix`) and surfaced live in the Duress Suffix settings panel as you type.

## Coercion-resistance features

### Three-tier vault

Three logical tiers, Low, Mid, High, each encrypted with an independent key:

- **Low**: Decoy / junk credentials. What you show under pressure.
- **Mid**: Daily-use accounts.
- **High**: Crypto keys, banking, identity documents.

### Chaos sequence

At vault creation, you define a secret sequence of 2-6 vault actions (e.g. "Unlock Mid → Wipe Low → Unlock High"). Perform this sequence under duress, even across multiple sessions, and the vault **silently rotates Low and High tiers**. The attacker then sees your real High-tier data labeled "Low (junk)," and your junk labeled "High." No visible confirmation. No error. Just silent rotation.

The sequence is stored encrypted. It cannot be changed after creation.

### Real vs fake wipes

Wipe commands issued during a chaos sequence are **fake**: they report success without touching data. Real wipes perform a 3-pass overwrite before clearing entries.

### Seed B backups

An independent 512-bit backup key, never derived from or related to your master password. After a chaos swap, restoring a backup from before the swap gives an attacker stale/rotated data.

### Silent SOS alert

Blinks the Caps Lock LED in Morse code (SOS) with zero network activity, zero file writes, zero OS log entries. Undetectable to screen-watchers.

---

## Features

### Password management
- Three encrypted tiers, each with independent key
- Custom fields per entry: Text, Hidden (encrypted), Boolean
- TOTP 2FA: Standard RFC 6238, Steam Guard, Yandex OTP, mOTP
- `otpauth://` URI import (paste from QR scanner)
- Password expiry tracking with per-entry configurable periods
- Favorites, tags, notes, URL
- Password age display and expiry warnings inline on entry cards
- One-click copy for password and username (auto-clears clipboard in 10s)
- Inline password change with re-encryption

### Password generator
- **Random**: 1-4096 characters, configurable charset
- **Diceware**: 7,774-word EFF large wordlist, configurable separator/capitalization
- **PIN**: 1-4096 digits
- **Pronounceable**: Alternating consonant-vowel syllables
- **Apple-style**: `xxxxxx-xxxxxx-xxxxxx` mixed case + digits
- Inline entropy meter (bits) and strength label
- Inline breach check on generated passwords

### Security report (per tier)
- 0-100 security score
- Strength distribution chart (Very Weak → Excellent)
- Reused password detection with grouped entry lists
- Password expiry summary (Expired / Expiring Soon / Healthy / Untracked)
- Breach summary (Breached / Clean / Unchecked)
- Actionable recommendations
- One-click tier-wide breach scan

### Breach detection
- Offline HIBP k-anonymity: SHA-1 of password → 5-char prefix lookup in local SQLite
- Built-in top-200 common password fallback (always active, no DB needed)
- Full 900MB+ HIBP database via in-app one-click download (background thread, live progress, cancel + resume, user-configurable speed cap) or `scripts/download_hibp.py`
- Per-entry breach status cached, shown inline on entry cards

### Master password change
- Full re-encryption of every password, TOTP secret, hidden custom field, and attachment across all three tiers
- Optional per-tier salt rotation
- Chaos slot_map preserved, tier rotation state survives the rekey
- Old key zeroed from memory before new key is installed
- Automatically replaces step 0 of the auth chain (see below) without touching any other configured steps

### Multi-step master entry
The vault can require more than just a password before it opens. Configure an ordered chain of:
- **Extra passwords**, additional passphrases, verified in sequence
- **Pattern**, Android-style 3×3 dot-connect grid (drag to draw, minimum 4 dots), hashed with Argon2id like everything else
- **Security questions**, freeform Q&A, answer normalised (trimmed + lowercased) before hashing

Every step must pass, in order, before the vault unlocks. A wrong answer at *any* step returns the same generic error, there's no way to tell which step failed. Step 0 is always the master password and can only be changed (not removed) via Change Master Password; extra steps can be added or removed freely once unlocked.

### Emergency access (Shamir secret sharing)
Split a recovery key into *N* shares using Shamir's Secret Sharing, requiring any *M* of them to recover the vault, fewer than that reveal nothing, even combined. Distribute shares to trusted people or separate safe locations.

- Shares are shown exactly once at setup time; Mithrad never stores them
- The recovery blob lives in a small plaintext-adjacent section of the vault file (outside the master-key-encrypted body) so it's readable *without* the master password, but it contains no usable secret on its own, only an Argon2id-verified, recovery-key-encrypted copy of the master key
- Recovering resets the auth chain to just a new password the user sets during recovery, any pattern/security-question steps are dropped (the user couldn't prove them anyway) and emergency access itself is consumed, ready to be reconfigured

### Scheduled backups
Whole-vault backups, encrypted independently of the master password using Seed B (shown once at vault creation, also kept inside the encrypted vault body so scheduled backups work without re-prompting).

- Daily / weekly / monthly schedule, checked automatically on every unlock
- Configurable output folder and retention count (oldest pruned first)
- A backup is the *exact* vault file bytes at that point in time, wrapped in a second Seed-B-keyed encryption layer, restoring never bypasses the master-key encryption layer underneath. After restoring, unlock normally with whatever password/auth-chain was active when that backup was taken

### Safety
- Global panic wipe: 3-pass overwrite of every entry in every tier, then vault file deletion
- Per-tier wipe (respects chaos sequence fake-wipe logic)
- Auto-lock with configurable timeout (1 min, never)
- System tray with quick lock, SOS alert, and panic wipe
- Light in-app throttle on failed unlock/auth-step attempts (up to 4s delay) to deter rapid interactive guessing, on top of, not instead of, Argon2id's offline brute-force resistance

---

## Getting started

### Requirements
- Rust (stable, 1.75+), [rustup.rs](https://rustup.rs)
- Node.js 18+
- Tauri system prerequisites:
  - **Windows**: WebView2 + Microsoft C++ Build Tools
  - **macOS**: Xcode Command Line Tools
  - **Linux**: `webkit2gtk libssl-dev libgtk-3-dev`

### Run in development
```bash
npm install
npm run tauri dev
```

### Build release binary
```bash
npm run tauri build
```

### Install offline breach database (optional, recommended)
```bash
# Compact mode (~10MB, covers common passwords + their full HIBP buckets)
python scripts/download_hibp.py \
  --output ~/.local/share/Mithrad/hibp_prefixes.db \
  --top 50000

# Full mode (~900MB, covers all 1M+ prefixes, takes 30-90 min)
python scripts/download_hibp.py \
  --output ~/.local/share/Mithrad/hibp_prefixes.db
```

---

## Vault file format

```
[0..5]    magic "MTHR2"
[5..37]   master_salt        (32 bytes plaintext, needed to bootstrap Argon2id)
[37..41]  emergency_len      (u32 big-endian, 0 if no emergency access configured)
[41..L]   emergency_blob     (JSON, only present if emergency_len > 0, see below)
[L..]     encrypted_body     (AES-256-GCM encrypted JSON of TieredVault struct)
```

The vault file at rest reveals only the master salt and, if emergency access is configured, the share threshold/total count. The `emergency_blob` section contains no usable secret on its own, only an Argon2id verifier and a recovery-key-encrypted copy of the master key, recoverable only by combining enough Shamir shares (which Mithrad never stores). Without either the master password or enough emergency shares, the encrypted body is computationally infeasible to decrypt (Argon2id with 256MB memory cost).

Vaults created by earlier Mithrad versions (a bare 32-byte salt + encrypted body, no magic/emergency section) are read transparently and upgraded to this format on next save.

---

## Project structure

```
Mithrad/
├── src/                              # React frontend (TypeScript)
│   ├── App.tsx                       # Screen router + menu/shortcut dispatcher
│   ├── hooks/
│   │   ├── useVault.ts                # Global vault state + multi-step unlock flow
│   │   └── useTheme.ts                # Light/dark/system theme + F2 cycling
│   ├── lib/
│   │   ├── tauri-bridge.ts            # Fully typed IPC wrappers (60+ commands)
│   │   └── icon-picker.ts             # Local image → data-URI for entry icons
│   └── components/
│       ├── UnlockScreen.tsx          # Master password + multi-step auth prompts
│       ├── RecoveryScreen.tsx        # Emergency-shares disaster recovery
│       ├── PatternInput.tsx          # Android-style 3×3 drag-to-draw pattern lock
│       ├── SetupScreen.tsx           # Vault creation + chaos sequence builder
│       ├── VaultView.tsx             # Main listing with sidebar nav
│       ├── EntryForm.tsx             # Add entry (all fields, TOTP, custom fields)
│       ├── EntryDetail.tsx           # View/edit entry, TOTP timer, breach check
│       ├── EntryIcon.tsx             # Icon/letter-avatar renderer
│       ├── EntryHistoryPanel.tsx     # 365-day per-entry edit history
│       ├── AttachmentsPanel.tsx      # Lazy-loaded encrypted file attachments
│       ├── TrashScreen.tsx           # Recycle bin (restore / delete forever)
│       ├── ImportExportScreen.tsx    # Bitwarden/LastPass import, JSON/CSV export
│       ├── PasswordGeneratorScreen.tsx  # 5-mode generator + entropy + history
│       ├── SecurityReportScreen.tsx  # Score, strength dist, reuse, expiry, breach
│       ├── ThemeEditor.tsx           # Full custom theme editor + import/export
│       ├── SettingsScreen.tsx        # Settings hub
│       ├── SecurityChainPanel.tsx    # Manage multi-step auth chain
│       ├── EmergencyAccessPanel.tsx  # Set up/clear Shamir emergency access
│       ├── BackupsPanel.tsx          # Scheduled backups + manual restore
│       └── PanicConfirm.tsx          # Global wipe confirmation modal
│
└── src-tauri/src/                    # Rust backend
    ├── main.rs                       # Tauri entry + all IPC commands
    ├── auth_chain.rs                 # Multi-step auth (Password/Pattern/SecQ) + Shamir emergency blob
    ├── vault_file.rs                 # On-disk file format (v2: magic + salt + emergency section + body)
    ├── backup_scheduler.rs           # Scheduled-backup config + due-check + file pruning
    ├── import_export.rs              # Bitwarden/LastPass/Mithrad parsers + JSON/CSV builders
    ├── config.rs                     # Non-sensitive app config (window/tray/zoom/backup schedule)
    ├── crypto/
    │   ├── argon2.rs                 # Argon2id key derivation
    │   ├── aes.rs                    # AES-256-GCM encrypt/decrypt
    │   └── sharding.rs               # Shamir secret sharing (M-of-N)
    ├── vault/
    │   ├── entry.rs                  # Entry + EntrySummary + custom fields + TOTP + history types
    │   ├── chaos.rs                  # Chaos sequence engine
    │   ├── wipe.rs                   # Real/fake wipe logic
    │   ├── tiered.rs                 # 3-tier vault core (now carries auth_chain, emergency_blob, seed_b)
    │   ├── rekey.rs                  # Master password change (full re-encryption)
    │   ├── backup.rs                 # Seed B per-tier + whole-vault backup encryption
    │   └── lock.rs                   # Auto-lock + clipboard clear
    ├── totp/mod.rs                   # RFC 6238 + Steam Guard + Yandex + mOTP
    ├── password/
    │   ├── gen.rs                    # 5-mode ChaCha20 generator (up to 4096 chars)
    │   └── eff_wordlist.txt          # 7,774-word EFF large wordlist
    ├── breach/mod.rs                 # Offline HIBP k-anonymity breach detection
    ├── analytics/mod.rs              # Security score, strength dist, reuse detection
    └── alert/mod.rs                  # Caps Lock SOS blinker (cross-platform)
```

---

## IPC commands (60+ total)

Grouped by area, every command is fully typed end-to-end (Rust ↔ `tauri-bridge.ts`).

**Vault lifecycle & multi-step auth**
`vault_exists` · `create_vault` · `unlock_vault` · `verify_auth_step` · `lock_vault` · `lock_status` · `change_master_password` · `list_auth_steps` · `add_password_step` · `add_pattern_step` · `add_security_question_step` · `remove_auth_step`

**Emergency access (Shamir)**
`setup_emergency_access` · `clear_emergency_access` · `emergency_access_status` · `recover_vault_with_shares`

**Scheduled backups**
`get_backup_schedule` · `set_backup_schedule` · `run_backup_now` · `check_and_run_scheduled_backup` · `list_backup_files` · `restore_from_backup_file`

**Entries**
`list_entries` · `add_entry` · `update_entry` · `get_password` · `copy_password` · `copy_username` · `delete_entry` · `toggle_favorite` · `set_password` · `set_icon`

**Trash / recycle bin**
`list_trash` · `restore_from_trash` · `delete_forever` · `empty_trash` · `trash_count`

**Entry history**
`list_entry_history` · `clear_entry_history`

**Attachments**
`list_attachments` · `get_attachment_data` · `add_attachment` · `delete_attachment`

**Import / export**
`import_entries` (Bitwarden JSON · LastPass CSV · Mithrad JSON) · `export_entries` (JSON · CSV)

**Wipe & chaos**
`wipe_tier` · `global_panic` · `feed_chaos`

**Password generator**
`generate_password` · `generate_diceware` · `password_entropy` · `suggest_strong_password`

**TOTP**
`get_totp` · `copy_totp`

**Breach detection & security report**
`breach_db_status` · `check_password_breach` · `check_tier_breaches` · `security_report`

**Breach database management**
`breach_db_download` (starts a background crawl, returns immediately) · `breach_db_progress` (live percent/entries/ETA snapshot) · `breach_db_cancel` (checkpointed, the next run resumes) · `breach_db_check_update` · `breach_db_delete`

**Alerts & settings**
`trigger_alert` · `set_auto_lock_timeout` · `get_app_config` · `set_app_config`

**Window / tray / external links**
`open_url` · `hide_to_tray` · `toggle_always_on_top` · `toggle_fullscreen`

## License

MIT. Use it, fork it, ship it.

---

## Author

Built by **Mohsen Jafari** ([github.com/mh3nj](https://github.com/mh3nj)).
Issues, feature requests, and bug reports: [github.com/mh3nj/Mithrad/issues](https://github.com/mh3nj/Mithrad/issues)

---

*Built to be the password manager that doesn't assume you'll hand it over willingly.*
