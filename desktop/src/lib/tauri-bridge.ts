// src/lib/tauri-bridge.ts
// Typed wrappers around Tauri's invoke(), never call invoke() directly in components.

import { invoke } from "@tauri-apps/api/tauri";

// Core types

export type Tier = "low" | "mid" | "high";

export type EntryKind =
  | "login"
  | "credit_card"
  | "identity"
  | "ssh_key"
  | "secure_note"
  | "folder";

export type ChaosStep =
  | "unlock_low"
  | "unlock_mid"
  | "unlock_high"
  | "wipe_low"
  | "wipe_mid"
  | "wipe_high"
  | "swap_low_high"
  | "swap_mid_high"
  | "swap_low_mid";

export type TotpKind = "totp" | "steam" | "yandex" | "motp";
export type GeneratorMode =
  | "random"
  | "diceware"
  | "pin"
  | "pronounceable"
  | "apple_style";

export interface CustomFieldInput {
  label: string;
  kind: "text" | "hidden" | "boolean";
  value: string;
}

export interface CustomFieldView {
  id: string;
  label: string;
  kind: "text" | "hidden" | "boolean";
  value: string;
}

export interface TotpConfigData {
  kind: TotpKind;
  digits: number;
  period: number;
  algorithm: string;
  pin_required: boolean;
}

export interface EntrySummary {
  id: string;
  tier: Tier;
  entry_kind: EntryKind;
  folder_id: string | null;
  title: string;
  username: string;
  url: string;
  icon_url?: string;
  notes: string | null;
  has_totp: boolean;
  tags: string[];
  favorite: boolean;
  pinned: boolean;
  updated_at: number;
  password_age_days: number;
  days_until_expiry: number | null;
  custom_field_count: number;
  attachment_count: number;
}

export interface NewEntryRequest {
  tier: Tier;
  entry_kind?: EntryKind;
  folder_id?: string;
  title: string;
  username: string;
  password: string;
  url: string;
  icon_url?: string;
  notes?: string;
  tags: string[];
  favorite?: boolean;
  expiry_days?: number;
  custom_fields?: CustomFieldInput[];
  totp_input?: string; // otpauth:// URI or raw base32
  totp_pin?: string; // for Yandex / mOTP
  totp_kind?: TotpKind; // explicit kind override (required for raw base32 secrets)
}

export interface PasswordOptions {
  mode: GeneratorMode;
  // Random
  length: number;
  uppercase: boolean;
  lowercase: boolean;
  numbers: boolean;
  symbols: boolean;
  custom_chars?: string;
  exclude?: string;
  // Diceware
  word_count: number;
  separator: string;
  capitalize: boolean;
  include_number: boolean;
  // PIN
  pin_length: number;
}

export interface TotpResult {
  code: string;
  remaining: number;
  period: number;
}

export interface StrengthDistribution {
  very_weak: number;
  weak: number;
  fair: number;
  strong: number;
  excellent: number;
  total: number;
}

export interface ReusedGroup {
  entry_ids: string[];
  entry_titles: string[];
}

export interface ExpirySummary {
  expired: number;
  expiring_soon: number;
  healthy: number;
  untracked: number;
}

export interface AppConfig {
  closeToTray: boolean;
  lockOnHide: boolean;
  alwaysOnTop: boolean;
  zoom: number;
  windowWidth: number;
  windowHeight: number;
  autoStart: boolean;
  startMinimized: boolean;
  clipboardClearSecs: number;
}

export interface TrashSummary {
  id: string;
  tier: Tier;
  entry_kind: EntryKind;
  folder_id: string | null;
  title: string;
  username: string;
  url: string;
  deleted_at: number; // Unix timestamp (seconds)
  has_totp: boolean;
  favorite: boolean;
}

export interface SecurityReport {
  tier: Tier;
  total_entries: number;
  strength_dist: StrengthDistribution;
  reused_groups: ReusedGroup[];
  weak_entry_ids: string[];
  expiry: ExpirySummary;
  score: number;
  recommendations: string[];
}

// Vault lifecycle

export type StepKind = "password" | "pattern" | "security_question";

export interface StepInfo {
  index: number;
  kind: StepKind;
  question: string; // only populated for security_question steps
}

export interface UnlockProgress {
  fully_unlocked: boolean;
  next_step: StepInfo | null;
  /** True when this unlock attempt was a wrong password with a reveal
   * gesture configured: the app has switched to a fresh, fully-locked,
   * empty decoy vault and the REAL vault is hidden. The only way back to
   * the real data is entering the secret gesture (or the real password)
   * in the unlock field. */
  hidden: boolean;
  /** True when the duress suffix fired: the real vault (and every shadow
   * of it) was permanently deleted and a brand-new empty vault was created
   * in its place. The frontend resets to the first-launch setup flow. */
  wiped: boolean;
}

export const vaultExists = () => invoke<boolean>("vault_exists");

// License

export interface LicenseStatus {
  licensed: boolean;
  reason: string | null;
  license_id: string | null;
  account_public_id: string | null;
  product: string | null;
  edition: string | null;
  expires_at: string | null;
}

export const licenseStatus = () => invoke<LicenseStatus>("license_status");

export const activateLicense = (path: string) =>
  invoke<LicenseStatus>("activate_license", { path });

export const appVersion = async () => {
  const { getVersion } = await import("@tauri-apps/api/app");
  return getVersion();
};
export const createVault = (password: string, chaosSequence: ChaosStep[]) =>
  invoke<{ seed_b_hex: string }>("create_vault", { password, chaosSequence });

/** Submits the master password (step 0). If the vault has extra auth-chain
 * steps configured, fully_unlocked will be false and next_step describes
 * what to prompt for next, call verifyAuthStep() with the user's answer. */
export const unlockVault = (password: string) =>
  invoke<UnlockProgress>("unlock_vault", { password });

/** Submits the answer for the current pending auth-chain step (extra
 * password, pattern, or security question). Keep calling this, reading
 * next_step each time, until fully_unlocked is true. */
export const verifyAuthStep = (answer: string) =>
  invoke<UnlockProgress>("verify_auth_step", { answer });

export const lockVault = () => invoke<void>("lock_vault");
export const lockStatus = () => invoke<boolean>("lock_status");
export const vaultFingerprintPhrase = () =>
  invoke<string>("vault_fingerprint_phrase");

// Multi-step auth chain management (Settings)

export const listAuthSteps = () => invoke<StepInfo[]>("list_auth_steps");
export const addPasswordStep = (password: string) =>
  invoke<void>("add_password_step", { password });
/** pattern: a string of unique digits 0-8 (3x3 grid indices), min length 4,
 * e.g. connecting top-left -> top-mid -> centre -> bottom-right = "0148" */
export const addPatternStep = (pattern: string) =>
  invoke<void>("add_pattern_step", { pattern });
export const addSecurityQuestionStep = (question: string, answer: string) =>
  invoke<void>("add_security_question_step", { question, answer });
export const removeAuthStep = (index: number) =>
  invoke<void>("remove_auth_step", { index });

// Emergency access (Shamir secret sharing)

export interface EmergencySetupResult {
  shares: string[];
  threshold: number;
  total: number;
}
export interface EmergencyStatus {
  configured: boolean;
  threshold: number | null;
  total: number | null;
}

export const setupEmergencyAccess = (threshold: number, total: number) =>
  invoke<EmergencySetupResult>("setup_emergency_access", { threshold, total });
export const clearEmergencyAccess = () =>
  invoke<void>("clear_emergency_access");
/** Works even while locked, only reveals threshold/total, never secrets. */
export const emergencyAccessStatus = () =>
  invoke<EmergencyStatus>("emergency_access_status");
/** Recovers a vault using emergency shares without the master password.
 * Sets a NEW master password and drops any extra auth-chain steps the
 * user can no longer prove. Works while locked. */
export const recoverVaultWithShares = (shares: string[], newPassword: string) =>
  invoke<void>("recover_vault_with_shares", { shares, newPassword });

// Scheduled backups

export interface BackupScheduleConfig {
  enabled: boolean;
  frequencyDays: number;
  outputDir: string;
  maxBackups: number;
  lastBackupAt: number;
}
export interface BackupFileInfo {
  filename: string;
  path: string;
  size_bytes: number;
  created_at: number;
}

export const getBackupSchedule = () =>
  invoke<BackupScheduleConfig>("get_backup_schedule");
export const setBackupSchedule = (schedule: BackupScheduleConfig) =>
  invoke<void>("set_backup_schedule", { schedule });
export const runBackupNow = () => invoke<string>("run_backup_now");
export const checkAndRunScheduledBackup = () =>
  invoke<string | null>("check_and_run_scheduled_backup");
export const listBackupFiles = (outputDir: string) =>
  invoke<BackupFileInfo[]>("list_backup_files", { outputDir });
/** Disaster recovery: overwrites the live vault file with a historical
 * backup. Works while locked. After this succeeds, unlock normally with
 * whatever password/auth-chain was active when the backup was taken. */
export const restoreFromBackupFile = (path: string, seedBHex: string) =>
  invoke<void>("restore_from_backup_file", { path, seedBHex });

export const changeMasterPassword = (
  oldPassword: string,
  newPassword: string,
  rotateTierSalts: boolean,
) =>
  invoke<void>("change_master_password", {
    oldPassword,
    newPassword,
    rotateTierSalts,
  });

// Duress suffix (covert panic-wipe trigger)
// Typing this suffix at the end of ANYTHING in the unlock field, the real
// password, or complete nonsense, wipes the real vault in the background
// and shows decoy entries instead, smoothly enough that nobody watching
// would notice. See auth_chain.rs's DuressConfig / trigger_duress_unlock.

/** Configures (or replaces) the covert duress suffix. Requires the
 * current master password so the backend can refuse a suffix the real
 * password already ends with, accepting one would mean every normal
 * login accidentally triggers the wipe. Pass an empty suffix to clear
 * it via this same call, or use clearDuressSuffix directly. */
export const configureDuressSuffix = (
  suffix: string,
  currentPassword: string,
) => invoke<void>("configure_duress_suffix", { suffix, currentPassword });
/** Also requires the current master password, disabling a dead-man's
 * switch shouldn't be reachable from a merely-unlocked session (e.g. a
 * stolen unlocked laptop) without proving you know the real password. */
export const clearDuressSuffix = (currentPassword: string) =>
  invoke<void>("clear_duress_suffix", { currentPassword });
export const duressSuffixConfigured = () =>
  invoke<boolean>("duress_suffix_configured");

// Gesture reveal (hidden-vault mode)
// When a reveal gesture is configured, entering a WRONG master password
// "opens" a fresh, fully-locked, empty decoy vault instead of showing an
// error. The real vault stays untouched on disk, and only the secret
// gesture (entered into the normal unlock field) brings it back.

export interface GestureStatus {
  configured: boolean;
  /** "password" | "pattern" | "security_question", the input type the
   * reveal gesture uses. Null when not configured. */
  kind: "password" | "pattern" | "security_question" | null;
}

export const gestureStatus = () => invoke<GestureStatus>("gesture_status");
/** Configures (or replaces) the reveal gesture. kind: "password" (any
 * typed string), "pattern" (3x3 dot-string, e.g. "0148"), or
 * "security_question" (free text). Requires the current master password;
 * the backend refuses a gesture equal to the master password or ending
 * with the duress suffix. */
export const configureGesture = (
  kind: Exclude<GestureStatus["kind"], null>,
  gesture: string,
  currentPassword: string,
) => invoke<void>("configure_gesture", { kind, gesture, currentPassword });
export const clearGesture = (currentPassword: string) =>
  invoke<void>("clear_gesture", { currentPassword });

// Entries

export const listEntries = (tier: Tier) =>
  invoke<EntrySummary[]>("list_entries", { tier });
export const getCustomFields = (entryId: string) =>
  invoke<CustomFieldView[]>("get_custom_fields", { entryId });
export const addEntry = (req: NewEntryRequest) =>
  invoke<string>("add_entry", { req });
export const getPassword = (entryId: string) =>
  invoke<string>("get_password", { entryId });
export const copyPassword = (entryId: string) =>
  invoke<void>("copy_password", { entryId });
export const copyUsername = (entryId: string) =>
  invoke<void>("copy_username", { entryId });
export const copyText = (text: string) =>
  invoke<void>("copy_text", { text });
export const deleteEntry = (entryId: string) =>
  invoke<void>("delete_entry", { entryId });
export const toggleFavorite = (entryId: string) =>
  invoke<boolean>("toggle_favorite", { entryId });
export const togglePinned = (entryId: string) =>
  invoke<boolean>("toggle_pinned", { entryId });
export const setPassword = (entryId: string, newPassword: string) =>
  invoke<void>("set_password", { entryId, newPassword });

export interface UpdateEntryRequest {
  entryId: string;
  title?: string;
  username?: string;
  url?: string;
  iconUrl?: string;
  clearIcon?: boolean;
  folderId?: string;
  clearFolder?: boolean;
  notes?: string;
  clearNotes?: boolean;
  tags?: string[];
  favorite?: boolean;
  expiryDays?: number;
  customFields?: CustomFieldInput[];
  totpInput?: string;
  totpPin?: string;
  totpKind?: TotpKind;
  clearTotp?: boolean;
}
export const updateEntry = (req: UpdateEntryRequest) =>
  invoke<void>("update_entry", { req });

/** Update just the icon, pass null to remove it. */
export const setIcon = (entryId: string, iconUrl: string | null) =>
  invoke<void>("set_icon", { entryId, iconUrl });

/** Move an entry from its current tier to another tier (drag-and-drop). */
export const moveEntryTier = (entryId: string, newTier: Tier) =>
  invoke<void>("move_entry_tier", { req: { entryId, newTier } });

// Trash / recycle bin

export const listTrash = () => invoke<TrashSummary[]>("list_trash");
export const restoreFromTrash = (entryId: string) =>
  invoke<void>("restore_from_trash", { entryId });
export const deleteForever = (entryId: string) =>
  invoke<void>("delete_forever", { entryId });
export const emptyTrash = () => invoke<number>("empty_trash");
export const trashCount = () => invoke<number>("trash_count");

// Wipe

export const wipeTier = (tier: Tier) => invoke<void>("wipe_tier", { tier });
export const globalPanic = () => invoke<void>("global_panic");
/** Factory reset (File -> Factory Reset...): deletes the current vault file
 * and every trace of it (decoy shadow, sync mirrors, registry entry) and
 * returns the app to the first-launch create-vault screen. Deliberately
 * works while locked, it's the recovery path for a login screen that can
 * never succeed because the vault file is already gone or unreadable. */
export const factoryReset = () => invoke<void>("factory_reset");

// Chaos

export const feedChaos = (action: ChaosStep) =>
  invoke<boolean>("feed_chaos", { action });

// Password generator

export const generatePassword = (opts: PasswordOptions) =>
  invoke<string>("generate_password", { opts });
export const generateDiceware = (wordCount: number) =>
  invoke<string[]>("generate_diceware", { wordCount });
export const passwordEntropy = (password: string) =>
  invoke<number>("password_entropy", { password });
export const suggestStrongPassword = () =>
  invoke<string>("suggest_strong_password");

// TOTP

export const getTotp = (entryId: string) =>
  invoke<TotpResult>("get_totp", { entryId });
export const copyTotp = (entryId: string) =>
  invoke<void>("copy_totp", { entryId });

// Security report

export const securityReport = (tier: Tier) =>
  invoke<SecurityReport>("security_report", { tier });

// Alert

// Settings

export const setAutoLockTimeout = (seconds: number) =>
  invoke<void>("set_auto_lock_timeout", { seconds });

/** Heartbeat: tells Rust the user is still active, so local-only actions
 * (search filtering, tier switching) keep the idle timer from expiring. */
export const recordActivity = () => invoke<void>("record_activity");

// App config (window/tray/zoom preferences, non-sensitive)

export const getAppConfig = () => invoke<AppConfig>("get_app_config");
export const setAppConfig = (config: AppConfig) =>
  invoke<void>("set_app_config", { newConfig: config });

// Window / tray / external links

/// Opens a URL in the user's default browser. Only http(s) URLs are permitted,
/// enforced on the Rust side, but the check is cheap to repeat here so the UI
/// can pre-validate before even invoking.
export const openUrl = (url: string) => invoke<void>("open_url", { url });

export const hideToTray = () => invoke<void>("hide_to_tray");
export const toggleAlwaysOnTop = () => invoke<boolean>("toggle_always_on_top");
export const setAlwaysOnTop = (enabled: boolean) =>
  invoke<boolean>("set_always_on_top", { enabled });
export const toggleFullscreen = () => invoke<boolean>("toggle_fullscreen");
export const setTrayIcon = (theme: string) =>
  invoke<void>("set_tray_icon", { theme });
export const setWindowSize = (width: number, height: number) =>
  invoke<void>("set_window_size", { width, height });
export const setAutoStart = (enabled: boolean) =>
  invoke<void>("set_auto_start", { enabled });

// Trash / recycle bin

// Helpers

export function strengthLabel(bits: number): { label: string; color: string } {
  if (bits < 28) return { label: "Very Weak", color: "#ff4444" };
  if (bits < 36) return { label: "Weak", color: "#ff8800" };
  if (bits < 60) return { label: "Fair", color: "#facc15" };
  if (bits < 128) return { label: "Strong", color: "#4ade80" };
  return { label: "Excellent", color: "#00c896" };
}

export function defaultPasswordOptions(): PasswordOptions {
  return {
    mode: "random",
    length: 24,
    uppercase: true,
    lowercase: true,
    numbers: true,
    symbols: true,
    word_count: 5,
    separator: "-",
    capitalize: true,
    include_number: true,
    pin_length: 6,
  };
}

// Entry history

export type HistoryValue =
  | { kind: "Plain"; data: string }
  | { kind: "Redacted" }
  | { kind: "None" };

export interface HistoryRecord {
  id: string;
  timestamp: number;
  field: string;
  old_value: HistoryValue;
  new_value: HistoryValue;
}

export const listEntryHistory = (entryId: string) =>
  invoke<HistoryRecord[]>("list_entry_history", { entryId });
export const clearEntryHistory = (entryId: string) =>
  invoke<void>("clear_entry_history", { entryId });

// Attachments

export interface AttachmentMeta {
  id: string;
  filename: string;
  mime_type: string;
  size: number;
}

export const listAttachments = (entryId: string) =>
  invoke<AttachmentMeta[]>("list_attachments", { entryId });
export const getAttachmentData = (entryId: string, attachmentId: string) =>
  invoke<string>("get_attachment_data", { entryId, attachmentId });
export const addAttachment = (
  entryId: string,
  filename: string,
  mimeType: string,
  dataB64: string,
) => invoke<string>("add_attachment", { entryId, filename, mimeType, dataB64 });
export const deleteAttachment = (entryId: string, attachmentId: string) =>
  invoke<void>("delete_attachment", { entryId, attachmentId });

// Import / Export

export type ImportFormat =
  | "bitwarden_json"
  | "lastpass_csv"
  | "mithrad_json"
  | "1password_csv"
  | "1password_1pux";
export type ExportFormat = "json" | "csv";

export interface ImportResult {
  imported: number;
  skipped: number;
  errors: string[];
}

export const importEntries = (format: ImportFormat, data: string, tier: Tier) =>
  invoke<ImportResult>("import_entries", { req: { format, data, tier } });

export const exportEntries = (tier: Tier, format: ExportFormat) =>
  invoke<string>("export_entries", { req: { tier, format } });

// Access policy (parental controls / travel mode)

export interface TimeWindow {
  start_minute: number; // 0..1439
  end_minute: number; // 0..1439
}

export interface TierPolicy {
  time_window: TimeWindow | null;
  pin_hash: string | null;
  pin_salt: string | null;
  travel_hidden: boolean;
}

export interface AccessPolicy {
  tiers: [TierPolicy, TierPolicy, TierPolicy]; // [low, mid, high]
  travel_mode_until: number | null;
}

export type AccessDenialReason =
  | { OutsideTimeWindow: { start_minute: number; end_minute: number } }
  | "TravelModeHidden"
  | "PinRequired";

export interface TierAccessStatus {
  accessible: boolean;
  reason: AccessDenialReason | null;
}

export const getAccessPolicy = () => invoke<AccessPolicy>("get_access_policy");

export const setTierTimeWindow = (tier: Tier, window: TimeWindow | null) =>
  invoke<void>("set_tier_time_window", { tier, window });

export const setTierPin = (tier: Tier, pin: string | null) =>
  invoke<void>("set_tier_pin", { tier, pin });

export const verifyTierPin = (tier: Tier, pin: string) =>
  invoke<boolean>("verify_tier_pin", { tier, pin });

export const setTravelMode = (tiers: Tier[], durationHours: number | null) =>
  invoke<void>("set_travel_mode", { tiers, durationHours });

export const clearTravelMode = () => invoke<void>("clear_travel_mode");

export const tierAccessStatus = (tier: Tier) =>
  invoke<TierAccessStatus>("tier_access_status", { tier });

/**
 * Parses the machine-readable error strings thrown by tier_key()/list_entries
 * ("TRAVEL_MODE_HIDDEN", "OUTSIDE_TIME_WINDOW:start:end", "PIN_REQUIRED")
 * into a structured shape the UI can branch on. Returns null for any other
 * (generic) error, callers should fall back to showing the raw message.
 */
export function parseTierAccessError(
  message: string,
):
  | { kind: "travel" }
  | { kind: "time_window"; start_minute: number; end_minute: number }
  | { kind: "pin" }
  | null {
  if (message === "TRAVEL_MODE_HIDDEN") return { kind: "travel" };
  if (message === "PIN_REQUIRED") return { kind: "pin" };
  const m = message.match(/^OUTSIDE_TIME_WINDOW:(\d+):(\d+)$/);
  if (m)
    return {
      kind: "time_window",
      start_minute: Number(m[1]),
      end_minute: Number(m[2]),
    };
  return null;
}

/** Formats minute-of-day (0-1439) as "HH:MM" for display. */
export function formatMinuteOfDay(minute: number): string {
  const h = Math.floor(minute / 60)
    .toString()
    .padStart(2, "0");
  const m = (minute % 60).toString().padStart(2, "0");
  return `${h}:${m}`;
}

// Family Mode: multi-vault registry

export interface VaultMeta {
  name: string;
  filename: string;
  color: string;
  created_at: number;
  is_admin: boolean;
}

export const listVaults = () => invoke<VaultMeta[]>("list_vaults");
export const currentVaultMeta = () =>
  invoke<VaultMeta | null>("current_vault_meta");

export const createNamedVault = (
  name: string,
  color: string,
  isAdmin: boolean,
) => invoke<VaultMeta>("create_named_vault", { name, color, isAdmin });

export const switchVault = (filename: string) =>
  invoke<void>("switch_vault", { filename });

export const renameVault = (filename: string, newName: string) =>
  invoke<void>("rename_vault", { filename, newName });

export const deleteVault = (filename: string) =>
  invoke<void>("delete_vault", { filename });

// LAN sync (family vaults)
//
// Backend commands exist and were built/reviewed this session (see
// TODO.md items 15/20/21), these are the first-ever frontend bindings
// for any of them. No UI calls any of this yet.

export interface DiscoveredDeviceInfo {
  device_id: string;
  device_name: string;
  address: string;
  tcp_port: number;
}

export type QueueOperation = "create" | "update" | "delete";

export interface QueueItem {
  id: string;
  origin_device_id: string;
  /** ISO-8601 with a bare "Z" suffix (not "+00:00"), see sync/dart_time.rs
   * for why that distinction matters here specifically. */
  created_at: string;
  operation: QueueOperation;
  entry_id: string;
  tier: Tier;
  /** Base64-encoded ciphertext, or null for a Delete (no payload). */
  encrypted_payload: string | null;
  /** Base64-encoded 12-byte nonce, or null for a Delete. */
  payload_nonce: string | null;
}

export const syncStart = (displayName: string) =>
  invoke<void>("sync_start", { displayName });

export const syncDeviceId = () => invoke<string>("sync_device_id");

export const syncDiscoveredDevices = () =>
  invoke<DiscoveredDeviceInfo[]>("sync_discovered_devices");

/** Best-effort auto-resolution of the trusted admin's current network
 * address (ip:port), or null if there's no trusted admin yet or it
 * isn't currently reachable on the LAN. A convenience layer, not a
 * replacement for manual entry, callers should still let the person
 * type an address when this returns null. */
export const syncResolveAdminAddress = () =>
  invoke<string | null>("sync_resolve_admin_address");

export const syncIsAdminOnThisDevice = () =>
  invoke<boolean>("sync_is_admin_on_this_device");

/** Returns the new admin identity's public key, hex-encoded. */
export const syncGenerateAdminIdentity = (passphrase: string) =>
  invoke<string>("sync_generate_admin_identity", { passphrase });

/** Returns the QR payload string to render as a QR code (admin side). */
export const syncCreatePairingOffer = (passphrase: string) =>
  invoke<string>("sync_create_pairing_offer", { passphrase });

/** Joining-device side: completes pairing after scanning the admin's QR
 * code. Tries every device currently visible on the LAN (see
 * service.rs's pair_using_scanned_qr), no address needed, the QR scan
 * itself is the trust anchor. On success, remembers the admin
 * (TrustedDeviceStore) so future syncPropose* calls resolve its address
 * automatically. */
export const syncPairWithScannedQr = (qrPayload: string, displayName: string) =>
  invoke<void>("sync_pair_with_scanned_qr", { qrPayload, displayName });

/** Admin side: items proposed by other devices, awaiting approval/rejection. */
export const syncPendingQueue = () => invoke<QueueItem[]>("sync_pending_queue");

export const syncRejectQueueItem = (itemId: string) =>
  invoke<void>("sync_reject_queue_item", { itemId });

/** Admin side: signs the item and pushes the approval back to the
 * proposing device at `memberAddress`. Requires the admin passphrase
 * to unlock the admin signing key, NOT the vault master password. */
export const syncApproveQueueItem = (
  itemId: string,
  adminPassphrase: string,
  memberAddress: string,
) =>
  invoke<void>("sync_approve_queue_item", {
    itemId,
    adminPassphrase,
    memberAddress,
  });

/** Proposing side: shares an entry this device ALREADY added locally
 * (via addEntry) with paired devices, by pushing it to the admin for
 * approval. The entry's full user-visible state propagates (including
 * custom fields, TOTP, attachments and edit history), see
 * sync/apply.rs's SyncEntryPayload for the exact wire shape.
 *
 * `adminAddress` is optional, omit it to auto-resolve from whichever
 * device this one is paired with (see resolve_admin_address, main.rs),
 * provided that device is currently visible on the LAN. Pass it
 * explicitly to override auto-resolution or before pairing has ever
 * happened. */
export const syncProposeCreate = (entryId: string, adminAddress?: string) =>
  invoke<void>("sync_propose_create", {
    entryId,
    adminAddress: adminAddress ?? null,
  });

/** Proposing side: shares a LOCAL EDIT (via updateEntry) with paired
 * devices that already have this entry. Snapshots the entry's current
 * full state of the same field set syncProposeCreate carries --
 * see sync/apply.rs's module doc comment for why this is a wholesale
 * snapshot, not a diff of what actually changed in this edit.
 * `adminAddress` is optional, see syncProposeCreate's doc comment. */
export const syncProposeUpdate = (entryId: string, adminAddress?: string) =>
  invoke<void>("sync_propose_update", {
    entryId,
    adminAddress: adminAddress ?? null,
  });

/** Proposing side: shares a deletion this device already made locally
 * (via deleteEntry) with paired devices. `entryTier` must be the
 * entry's tier, pass whatever tier context the delete happened in.
 * `adminAddress` is optional, see syncProposeCreate's doc comment. */
export const syncProposeDelete = (
  entryId: string,
  entryTier: Tier,
  adminAddress?: string,
) =>
  invoke<void>("sync_propose_delete", {
    entryId,
    entryTier,
    adminAddress: adminAddress ?? null,
  });

/** A full entry snapshot, as sent/received over sync --
 * mirrors sync/apply.rs's SyncEntryPayload field for field. Used by
 * SyncConflictSummary below to show both sides of a flagged conflict. */
export interface SyncEntryPayload {
  entry_kind: string;
  title: string;
  username: string;
  password: string;
  url: string;
  icon_url: string | null;
  folder_id: string | null;
  notes: string | null;
  tags: string[];
  favorite: boolean;
  pinned: boolean;
  custom_fields: {
    id: string;
    label: string;
    kind: string;
    value: string;
  }[];
  totp: {
    secret: string;
    pin: string | null;
    kind: string;
    digits: number;
    period: number;
    algorithm: string;
    pin_required: boolean;
  } | null;
  attachments: unknown[];
  history: unknown[];
  created_at: number | null;
  password_changed_at: number | null;
  expiry_days: number | null;
  base_updated_at: number | null;
}

/** One flagged sync-Update conflict awaiting human review, see
 * main.rs's SyncConflictSummary. `local` is null if the entry no
 * longer exists on this device at all. */
export interface SyncConflictSummary {
  item_id: string;
  entry_id: string;
  local: SyncEntryPayload | null;
  incoming: SyncEntryPayload;
}

/** Lists every sync conflict this device currently has decrypted values
 * for, a conflict whose tier isn't currently accessible is silently
 * omitted (call again after unlocking further tiers to see more). */
export const listSyncConflicts = () =>
  invoke<SyncConflictSummary[]>("list_sync_conflicts");

/** Resolves a flagged conflict: keepIncoming=true applies the incoming
 * update's fields, overwriting whatever's here now; keepIncoming=false
 * leaves the local entry untouched. Either way the conflict is removed
 * from the list once resolved. */
export const resolveSyncConflict = (itemId: string, keepIncoming: boolean) =>
  invoke<void>("resolve_sync_conflict", { itemId, keepIncoming });
