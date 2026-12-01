// src/components/SettingsScreen.tsx
import {
  IconAlertCircle,
  IconArrowLeft,
  IconCheck,
  IconChevronRight,
  IconClock,
  IconExternalLink,
  IconEye,
  IconEyeOff,
  IconGlobe,
  IconHardDrive,
  IconInfo,
  IconKeyRound,
  IconLayers,
  IconLifeBuoy,
  IconLock,
  IconMonitor,
  IconMoon,
  IconPalette,
  IconRefreshCw,
  IconShield,
  IconShieldCheck,
  IconSun,
  IconUsers,
  IconWrench,
} from "../lib/icons";
import { useState, useEffect } from "react";
import { useTheme } from "../hooks/useTheme";
import { useI18n, LANGUAGES } from "../lib/i18n";
import {
  APP_VERSION,
  BUILD_DATE,
  FIRST_PUBLISHED,
  formatReleaseDate,
} from "../lib/build-info";
import type { AppConfig } from "../lib/tauri-bridge";
import * as api from "../lib/tauri-bridge";
import SecurityChainPanel from "./SecurityChainPanel";
import EmergencyAccessPanel from "./EmergencyAccessPanel";
import DuressSuffixPanel from "./DuressSuffixPanel";
import BackupsPanel from "./BackupsPanel";
import ParentalControlsPanel from "./ParentalControlsPanel";
import FamilyVaultsPanel from "./FamilyVaultsPanel";
import SyncPanel from "./SyncPanel";
import SyncConflictsPanel from "./SyncConflictsPanel";
import ThemeStudioPanel from "./ThemeStudioPanel";
import NumberInput from "./NumberInput";

interface Props {
  onBack: () => void;
  onVaultSwitched: () => void;
}

type SettingsSection =
  | "main"
  | "change-pw"
  | "autolock"
  | "troubleshoot"
  | "security-chain"
  | "emergency-access"
  | "duress-suffix"
  | "backups"
  | "parental-controls"
  | "family-vaults"
  | "sync"
  | "sync-conflicts"
  | "theme-studio"
  | "language";

export default function SettingsScreen({ onBack, onVaultSwitched }: Props) {
  const [section, setSection] = useState<SettingsSection>("main");
  const { t } = useI18n();

  const titles: Record<SettingsSection, string> = {
    main: t("Settings"),
    "change-pw": t("Change Password"),
    autolock: t("Auto-Lock"),
    troubleshoot: t("Troubleshooting"),
    "security-chain": t("Security Chain"),
    "emergency-access": t("Emergency Access"),
    "duress-suffix": t("Duress Suffix"),
    backups: t("Backups"),
    "parental-controls": t("Parental Controls and Travel Mode"),
    "family-vaults": t("Family Vaults"),
    sync: t("LAN Sync"),
    "sync-conflicts": t("Sync Conflicts"),
    "theme-studio": t("Theme Studio"),
    language: t("Language"),
  };

  return (
    <div className="h-screen bg-vault-bg flex flex-col">
      <header className="h-14 border-b border-vault-border flex items-center gap-3 px-5 bg-vault-surface shrink-0">
        <button
          onClick={section === "main" ? onBack : () => setSection("main")}
          className="text-vault-muted hover:text-vault-text transition-colors"
        >
          <IconArrowLeft className="w-5 h-5 rtl:rotate-180" />
        </button>
        <h1 className="text-sm font-semibold text-vault-text">
          {titles[section]}
        </h1>
      </header>

      <div className="flex-1 overflow-y-auto p-5">
        <div
          className={
            section === "theme-studio" ? "max-w-3xl mx-auto" : "max-w-lg mx-auto"
          }
        >
          {section === "main" && <MainSettings onNav={setSection} />}
          {section === "change-pw" && (
            <ChangePasswordPanel onDone={() => setSection("main")} />
          )}
          {section === "autolock" && (
            <AutoLockPanel onDone={() => setSection("main")} />
          )}
          {section === "troubleshoot" && (
            <TroubleshootPanel onDone={() => setSection("main")} />
          )}
          {section === "security-chain" && <SecurityChainPanel />}
          {section === "emergency-access" && <EmergencyAccessPanel />}
          {section === "duress-suffix" && <DuressSuffixPanel />}
          {section === "backups" && <BackupsPanel />}
          {section === "parental-controls" && <ParentalControlsPanel />}
          {section === "family-vaults" && (
            <FamilyVaultsPanel onSwitched={onVaultSwitched} />
          )}
          {section === "sync" && <SyncPanel />}
          {section === "sync-conflicts" && <SyncConflictsPanel />}
          {section === "theme-studio" && <ThemeStudioPanel />}
          {section === "language" && <LanguagePanel />}
        </div>
      </div>
    </div>
  );
}

// Main settings menu

function MainSettings({
  onNav,
}: {
  onNav: (
    s:
      | "change-pw"
      | "autolock"
      | "troubleshoot"
      | "security-chain"
      | "emergency-access"
      | "duress-suffix"
      | "backups"
      | "parental-controls"
      | "family-vaults"
      | "sync"
      | "sync-conflicts"
      | "theme-studio"
      | "language",
  ) => void;
}) {
  const [config, setConfig] = useState<
    import("../lib/tauri-bridge").AppConfig | null
  >(null);
  const { currentThemeName, setTheme } = useTheme();
  const { t, lang } = useI18n();

  useEffect(() => {
    api
      .getAppConfig()
      .then(setConfig)
      .catch(() => {});
    // The native menu can flip Always on Top behind our back, so re-read
    // the config whenever the window regains focus.
    const onFocus = () => {
      api
        .getAppConfig()
        .then(setConfig)
        .catch(() => {});
    };
    window.addEventListener("focus", onFocus);
    return () => window.removeEventListener("focus", onFocus);
  }, []);

  const updateConfig = async (
    patch: Partial<import("../lib/tauri-bridge").AppConfig>,
  ) => {
    if (!config) return;
    const next = { ...config, ...patch };
    setConfig(next);
    try {
      await api.setAppConfig(next);
    } catch {}
  };

  return (
    <div className="space-y-3 fade-in">
      <Section label={t("Security")}>
        <SettingsRow
          icon={<IconLock className="w-4 h-4" />}
          label={t("Change Master Password")}
          sublabel={t("Re-encrypts all tiers with a new key")}
          onClick={() => onNav("change-pw")}
        />
        <SettingsRow
          icon={<IconClock className="w-4 h-4" />}
          label={t("Auto-Lock Timeout")}
          sublabel={t("How long before the vault locks itself")}
          onClick={() => onNav("autolock")}
        />
        <SettingsRow
          icon={<IconKeyRound className="w-4 h-4" />}
          label={t("Security Chain")}
          sublabel={t("Add an extra password, pattern or security question step")}
          onClick={() => onNav("security-chain")}
        />
        <SettingsRow
          icon={<IconLifeBuoy className="w-4 h-4" />}
          label={t("Emergency Access")}
          sublabel={t("Recover the vault through trusted shares if you lose the password")}
          onClick={() => onNav("emergency-access")}
        />
        <SettingsRow
          icon={<IconEyeOff className="w-4 h-4" />}
          label={t("Duress Word and Gesture")}
          sublabel={t("A secret word that runs your chaos sequence, and a wrong password that hides the vault")}
          onClick={() => onNav("duress-suffix")}
        />
        <SettingsRow
          icon={<IconHardDrive className="w-4 h-4" />}
          label={t("Backups")}
          sublabel={t("Scheduled encrypted backups that do not need your password")}
          onClick={() => onNav("backups")}
        />
      </Section>

      {config && (
        <Section label={t("Privacy")}>
          <div className="px-4 py-3 space-y-1.5">
            <div className="flex items-center justify-between gap-4">
              <div>
                <p className="text-sm text-vault-text">
                  {t("Clear clipboard after")}
                </p>
                <p className="text-xs text-vault-muted">
                  {t(
                    "Copied secrets are removed from the clipboard after this many seconds.",
                  )}
                </p>
              </div>
              <div className="flex items-center gap-2 shrink-0">
                <NumberInput
                  min={0}
                  max={600}
                  value={config.clipboardClearSecs}
                  ariaLabel={t("Clipboard clear delay in seconds")}
                  onCommit={(n) => updateConfig({ clipboardClearSecs: n })}
                  className="w-20 bg-vault-card border border-vault-border rounded-lg px-2 py-1.5
 text-sm text-end text-vault-text font-mono focus:border-vault-accent/60 focus:outline-none"
                />
                <span className="text-xs text-vault-muted">{t("seconds")}</span>
              </div>
            </div>
            <p className="text-xs text-vault-muted">
              {t("Set 0 to never clear the clipboard automatically.")}
            </p>
          </div>
        </Section>
      )}

      <Section label={t("Family")}>
        <SettingsRow
          icon={<IconUsers className="w-4 h-4" />}
          label={t("Family Vaults")}
          sublabel={t("Separate vaults for each family member")}
          onClick={() => onNav("family-vaults")}
        />
        <SettingsRow
          icon={<IconRefreshCw className="w-4 h-4" />}
          label={t("LAN Sync")}
          sublabel={t("Review changes proposed by paired devices")}
          onClick={() => onNav("sync")}
        />
        <SettingsRow
          icon={<IconAlertCircle className="w-4 h-4" />}
          label={t("Sync Conflicts")}
          sublabel={t("Resolve edits from paired devices that could not be applied automatically")}
          onClick={() => onNav("sync-conflicts")}
        />
        <SettingsRow
          icon={<IconShieldCheck className="w-4 h-4" />}
          label={t("Parental Controls and Travel Mode")}
          sublabel={t("Time windows, PIN gates and travel hiding for each tier")}
          onClick={() => onNav("parental-controls")}
        />
      </Section>

      <Section label={t("Appearance")}>
        <div className="px-4 py-3 space-y-2">
          <p className="text-sm text-vault-text">{t("Theme")}</p>
          <div className="grid grid-cols-3 gap-2">
            {(["light", "dark", "system"] as const).map((mode) => (
              <button
                key={mode}
                onClick={() => setTheme(mode)}
                className={`flex flex-col items-center gap-1.5 rounded-xl border py-2.5 px-2 text-xs transition-all
 ${
   currentThemeName === mode
     ? "border-vault-accent/60 bg-vault-accent/5 text-vault-accent"
     : "border-vault-border text-vault-muted hover:text-vault-text"
 }`}
              >
                {mode === "light" && <IconSun className="w-4 h-4" />}
                {mode === "dark" && <IconMoon className="w-4 h-4" />}
                {mode === "system" && <IconMonitor className="w-4 h-4" />}
                <span>{t(mode === "light" ? "Light" : mode === "dark" ? "Dark" : "System")}</span>
              </button>
            ))}
          </div>
          <p className="text-xs text-vault-muted">
            {t("Press F2 anywhere to cycle themes.")}
          </p>
          <button
            onClick={() => onNav("theme-studio")}
            className="w-full flex items-center justify-between px-3 py-2.5 rounded-xl
 border border-vault-border hover:bg-vault-card/50 transition-colors text-start mt-1"
          >
            <div className="flex items-center gap-3">
              <IconPalette className="w-4 h-4 text-vault-muted" />
              <div>
                <p className="text-sm text-vault-text">{t("Theme Studio")}</p>
                <p className="text-xs text-vault-muted mt-0.5">
                  {t("Browse the theme pack, preview, edit and save your own")}
                </p>
              </div>
            </div>
            <IconChevronRight className="w-4 h-4 text-vault-muted rtl:rotate-180" />
          </button>
        </div>
      </Section>

      <Section label={t("Language and region")}>
        <button
          onClick={() => onNav("language")}
          className="w-full flex items-center gap-3 px-4 py-3 hover:bg-vault-card/50 transition-colors text-start"
        >
          <IconGlobe className="w-4 h-4 text-vault-muted" />
          <div className="flex-1">
            <p className="text-sm text-vault-text">{t("Language")}</p>
            <p className="text-xs text-vault-muted mt-0.5">
              {t("Current language: {name}", {
                name: LANGUAGES.find((l) => l.id === lang)?.native ?? "English",
              })}
            </p>
          </div>
          <IconChevronRight className="w-4 h-4 text-vault-muted rtl:rotate-180" />
        </button>
      </Section>

      {config && (
        <Section label={t("Window and tray")}>
          <ToggleRow
            label={t("Close to tray")}
            sublabel={t("The window hides instead of quitting")}
            value={config.closeToTray}
            onChange={(v) => updateConfig({ closeToTray: v })}
          />
          <ToggleRow
            label={t("Lock when hidden")}
            sublabel={t("The vault locks whenever the window goes to the tray")}
            value={config.lockOnHide}
            onChange={(v) => updateConfig({ lockOnHide: v })}
          />
          <ToggleRow
            label={t("Always on top")}
            sublabel={t(
              "Keep Mithrad above other windows. Turn this off to let it sit behind them like a normal app.",
            )}
            value={config.alwaysOnTop}
            onChange={async (v) => {
              // Use the explicit setter so the window and the saved config
              // always end up on the value the user picked. The old code
              // saved the config AND called the toggle command, which flips
              // the stored value a second time and left the window stuck on.
              try {
                const applied = await api.setAlwaysOnTop(v);
                setConfig({ ...config, alwaysOnTop: applied });
              } catch {
                // Fall back to a plain config save so the preference is
                // at least persisted for the next launch.
                await updateConfig({ alwaysOnTop: v });
              }
            }}
          />

          {/* Window resolution */}
          <WindowResolutionRow
            width={config.windowWidth}
            height={config.windowHeight}
            onChange={(w, h) => {
              updateConfig({ windowWidth: w, windowHeight: h });
              api.setWindowSize(w, h).catch(() => {});
            }}
          />

          {/* Auto-start */}
          <ToggleRow
            label={t("Launch on startup")}
            sublabel={t("Start Mithrad automatically when you sign in")}
            value={config.autoStart}
            onChange={async (v) => {
              await updateConfig({ autoStart: v });
              await api.setAutoStart(v).catch(() => {});
            }}
          />
          {config.autoStart && (
            <ToggleRow
              label={t("Start minimized to tray")}
              sublabel={t("The window stays in the tray until you click the icon")}
              value={config.startMinimized}
              onChange={(v) => updateConfig({ startMinimized: v })}
            />
          )}
        </Section>
      )}

      <Section label={t("Vault fingerprint")}>
        <VaultFingerprintRow />
      </Section>

      <Section label={t("About")}>
        <AboutPanel />
      </Section>

      <Section label={t("Troubleshooting")}>
        <SettingsRow
          icon={<IconAlertCircle className="w-4 h-4" />}
          label={t("Troubleshooting")}
          sublabel={t("Hardware acceleration and diagnostics")}
          onClick={() => onNav("troubleshoot")}
        />
      </Section>
    </div>
  );
}

// Language panel

function LanguagePanel() {
  const { t, lang, setLang } = useI18n();

  return (
    <div className="space-y-3 fade-in">
      <p className="text-xs text-vault-muted px-1 leading-relaxed">
        {t("English, Persian and German are included. Persian switches the layout to right to left.")}
      </p>
      {LANGUAGES.map((language) => (
        <button
          key={language.id}
          onClick={() => setLang(language.id)}
          className={`w-full flex items-center justify-between px-4 py-3 rounded-xl border text-sm transition-all
 ${
   lang === language.id
     ? "bg-vault-accent/10 border-vault-accent/40 text-vault-accent"
     : "bg-vault-surface border-vault-border text-vault-text hover:border-vault-accent/30"
 }`}
        >
          <span className="flex items-center gap-3">
            <span className="font-medium">{language.native}</span>
            <span className="text-xs text-vault-muted">{language.label}</span>
          </span>
          {lang === language.id && <IconCheck className="w-4 h-4" />}
        </button>
      ))}
    </div>
  );
}

// Toggle row

// Window resolution row: common presets plus a custom width and height.

const RESOLUTIONS = [
  { label: "800 x 600", w: 800, h: 600 },
  { label: "1024 x 768", w: 1024, h: 768 },
  { label: "1280 x 720", w: 1280, h: 720 },
  { label: "1280 x 800", w: 1280, h: 800 },
  { label: "1366 x 768", w: 1366, h: 768 },
  { label: "1440 x 900", w: 1440, h: 900 },
  { label: "1536 x 864", w: 1536, h: 864 },
  { label: "1600 x 900", w: 1600, h: 900 },
  { label: "1920 x 1080", w: 1920, h: 1080 },
  { label: "2560 x 1440", w: 2560, h: 1440 },
  { label: "Custom...", w: 0, h: 0 },
];

function WindowResolutionRow({
  width,
  height,
  onChange,
}: {
  width: number;
  height: number;
  onChange: (w: number, h: number) => void;
}) {
  const [custom, setCustom] = useState(false);
  const [customW, setCustomW] = useState(width);
  const [customH, setCustomH] = useState(height);
  const [open, setOpen] = useState(false);
  const { t } = useI18n();

  const matching = RESOLUTIONS.find((r) => r.w === width && r.h === height);
  const currentLabel =
    matching && !custom
      ? matching.label
      : t("Custom ({w} x {h})", { w: width, h: height });

  return (
    <div className="px-4 py-3 space-y-2 relative">
      <p className="text-sm text-vault-text">{t("Window resolution")}</p>

      <button
        onClick={() => setOpen((v) => !v)}
        className="w-full flex items-center justify-between px-3 py-2 rounded-lg
 border border-vault-border bg-vault-card text-sm text-vault-text
 hover:border-vault-accent/30 transition-colors"
      >
        <span>{currentLabel}</span>
        <IconChevronRight
          className={`w-4 h-4 text-vault-muted transition-transform ${open ? "rotate-90 rtl:-rotate-90" : "rtl:rotate-180"}`}
        />
      </button>

      {open && (
        <div className="space-y-1">
          {RESOLUTIONS.map((r) => (
            <button
              key={r.label}
              onClick={() => {
                if (r.w === 0) {
                  setCustom(true);
                  setCustomW(width);
                  setCustomH(height);
                } else {
                  setCustom(false);
                  onChange(r.w, r.h);
                }
                setOpen(false);
              }}
              className={`w-full text-start px-3 py-1.5 rounded-lg text-sm transition-colors
 ${
   r.w === width && r.h === height && !custom
     ? "bg-vault-accent/10 text-vault-accent"
     : "text-vault-text hover:bg-vault-card/50"
 }`}
            >
              {r.w === 0 ? t("Custom...") : r.label}
            </button>
          ))}
        </div>
      )}

      {custom && (
        <div className="flex items-center gap-2">
          <NumberInput
            min={800}
            max={3840}
            value={customW}
            ariaLabel={t("Custom width")}
            onCommit={setCustomW}
            className="w-full bg-vault-card border border-vault-border rounded-lg px-3 py-1.5
 text-sm text-vault-text font-mono focus:border-vault-accent/60 focus:outline-none"
          />
          <span className="text-vault-muted text-sm">x</span>
          <NumberInput
            min={600}
            max={2160}
            value={customH}
            ariaLabel={t("Custom height")}
            onCommit={setCustomH}
            className="w-full bg-vault-card border border-vault-border rounded-lg px-3 py-1.5
 text-sm text-vault-text font-mono focus:border-vault-accent/60 focus:outline-none"
          />
          <button
            onClick={() => {
              onChange(customW, customH);
              setOpen(false);
            }}
            className="shrink-0 text-xs text-vault-accent border border-vault-accent/30
 hover:bg-vault-accent/5 rounded-lg px-3 py-1.5 transition-colors"
          >
            {t("Apply")}
          </button>
        </div>
      )}

      <p className="text-xs text-vault-muted">
        {t("Takes effect now and on the next launch.")}
      </p>
    </div>
  );
}

function ToggleRow({
  label,
  sublabel,
  value,
  onChange,
}: {
  label: string;
  sublabel: string;
  value: boolean;
  onChange: (v: boolean) => void;
}) {
  return (
    <button
      onClick={() => onChange(!value)}
      className="w-full flex items-center gap-3 px-4 py-3 hover:bg-vault-card/50 transition-colors text-start"
    >
      <div className="flex-1">
        <p className="text-sm text-vault-text">{label}</p>
        <p className="text-xs text-vault-muted mt-0.5">{sublabel}</p>
      </div>
      <div
        className={`w-10 h-5 rounded-full border-2 transition-colors relative shrink-0
 ${value ? "bg-vault-accent border-vault-accent" : "bg-vault-card border-vault-border"}`}
      >
        <div
          className={`w-3.5 h-3.5 rounded-full bg-white absolute top-0.5 transition-transform
 ${value ? "translate-x-4" : "translate-x-0.5"}`}
        />
      </div>
    </button>
  );
}

// Troubleshoot panel

function TroubleshootPanel({ onDone }: { onDone: () => void }) {
  const [hwAccelDisabled, setHwAccelDisabled] = useState(false);
  const { t } = useI18n();

  const disableHwAccel = () => {
    // Tauri v1 doesn't expose a runtime API to disable HW acceleration, it
    // needs to be set at build time or via a launch flag. We direct the user
    // to the GitHub issue/docs instead, which is the correct approach.
    setHwAccelDisabled(true);
  };

  return (
    <div className="space-y-3 fade-in">
      <Section label={t("Display")}>
        <div className="px-4 py-4 space-y-4">
          <div className="space-y-2">
            <div className="flex items-start justify-between gap-4">
              <div>
                <p className="text-sm text-vault-text">
                  {t("Disable hardware acceleration")}
                </p>
                <p className="text-xs text-vault-muted mt-0.5 leading-relaxed">
                  {t("If Mithrad renders incorrectly or crashes on launch, turning off GPU acceleration can help. Add")}{" "}
                  <span className="font-mono text-vault-text">
                    --disable-gpu
                  </span>{" "}
                  {t("to your desktop shortcut or launch script.")}
                </p>
              </div>
              <button
                onClick={disableHwAccel}
                className={`shrink-0 text-xs px-3 py-1.5 rounded-lg border transition-colors
 ${
   hwAccelDisabled
     ? "text-vault-ok border-vault-ok/30 bg-vault-ok/5"
     : "text-vault-muted border-vault-border hover:text-vault-text"
 }`}
              >
                {hwAccelDisabled ? t("Note saved") : t("How to disable")}
              </button>
            </div>
          </div>
        </div>
      </Section>

      <Section label={t("Diagnostics")}>
        <div className="px-4 py-4 space-y-3">
          <p className="text-xs text-vault-muted leading-relaxed">
            {t("If something is broken, a short report helps track it down. Open an issue with your OS, the Mithrad version and the steps that led to the problem.")}
          </p>
          <div className="flex gap-2">
            <button
              onClick={() =>
                api
                  .openUrl(
                    "https://github.com/mh3nj/Mithrad/issues/new?template=bug_report.md",
                  )
                  .catch(() => {})
              }
              className="flex items-center gap-1.5 text-xs text-vault-accent border border-vault-accent/30
 hover:bg-vault-accent/5 rounded-lg px-3 py-2 transition-colors"
            >
              <IconExternalLink className="w-3.5 h-3.5" />
              {t("Open a bug report")}
            </button>
          </div>
          <div className="bg-vault-card border border-vault-border rounded-xl p-3">
            <p className="text-xs text-vault-muted font-mono leading-relaxed">
              {t("App")}: Mithrad v1.0.0
              <br />
              {t("Encryption")}: AES-256-GCM / Argon2id
              <br />
              {t("Vault: fully offline, no telemetry, no analytics")}
            </p>
          </div>
        </div>
      </Section>
    </div>
  );
}

// Change password panel

function ChangePasswordPanel({ onDone }: { onDone: () => void }) {
  const [oldPw, setOldPw] = useState("");
  const [newPw, setNewPw] = useState("");
  const [confirm, setConfirm] = useState("");
  const [showOld, setShowOld] = useState(false);
  const [showNew, setShowNew] = useState(false);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [success, setSuccess] = useState(false);
  const [rotateSalts, setRotate] = useState(true);
  const { t } = useI18n();

  const valid = newPw.length >= 8 && newPw === confirm && oldPw.length > 0;

  const submit = async () => {
    if (!valid) return;
    setLoading(true);
    setError(null);
    try {
      await api.changeMasterPassword(oldPw, newPw, rotateSalts);
      setSuccess(true);
      setTimeout(onDone, 1500);
    } catch (e: any) {
      setError(e.toString());
    }
    setLoading(false);
  };

  if (success) {
    return (
      <div className="flex flex-col items-center gap-3 py-12 fade-in">
        <div className="w-12 h-12 rounded-full bg-vault-ok/10 border border-vault-ok/30 flex items-center justify-center">
          <IconCheck className="w-6 h-6 text-vault-ok" />
        </div>
        <p className="text-sm text-vault-text">
          {t("Password changed.")}
        </p>
        <p className="text-xs text-vault-muted">
          {t("Every entry was re-encrypted with the new key.")}
        </p>
      </div>
    );
  }

  return (
    <div className="space-y-4 fade-in">
      <div className="bg-vault-surface border border-vault-border rounded-xl p-4 text-xs text-vault-muted leading-relaxed">
        <strong className="text-vault-text">
          {t("This re-encrypts every entry")}
        </strong>{" "}
        {t("in all three tiers with keys derived from your new password. It can take a few seconds. The chaos sequence and slot map stay as they are.")}
      </div>

      <PwField
        label={t("Current password")}
        value={oldPw}
        show={showOld}
        onChange={setOldPw}
        onToggle={() => setShowOld((v) => !v)}
      />
      <PwField
        label={t("New password (at least 8 characters)")}
        value={newPw}
        show={showNew}
        onChange={setNewPw}
        onToggle={() => setShowNew((v) => !v)}
      />
      <PwField
        label={t("Confirm new password")}
        value={confirm}
        show={showNew}
        onChange={setConfirm}
        onToggle={() => setShowNew((v) => !v)}
      />

      {confirm && newPw !== confirm && (
        <p className="text-vault-danger text-xs">{t("The passwords do not match")}</p>
      )}

      <label className="flex items-center gap-2 cursor-pointer">
        <input
          type="checkbox"
          checked={rotateSalts}
          onChange={(e) => setRotate(e.target.checked)}
          className="accent-vault-accent"
        />
        <span className="text-xs text-vault-muted">
          {t("Also rotate the per-tier salts (recommended)")}
        </span>
      </label>

      {error && <p className="text-vault-danger text-xs">{error}</p>}

      <button
        onClick={submit}
        disabled={!valid || loading}
        className="w-full bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-40
 text-on-accent rounded-xl py-3 text-sm font-medium flex items-center justify-center gap-2"
      >
        {loading ? (
          <>
            <span className="w-4 h-4 border-2 border-current/30 border-t-current rounded-full animate-spin" />{" "}
            {t("Re-encrypting...")}
          </>
        ) : (
          t("Change password")
        )}
      </button>
    </div>
  );
}

// Auto-lock panel

function AutoLockPanel({ onDone }: { onDone: () => void }) {
  const [selected, setSelected] = useState(300);
  const [saved, setSaved] = useState(false);
  const { t } = useI18n();

  const OPTIONS = [
    { label: t("1 minute"), value: 60 },
    { label: t("5 minutes"), value: 300 },
    { label: t("15 minutes"), value: 900 },
    { label: t("30 minutes"), value: 1800 },
    { label: t("1 hour"), value: 3600 },
    { label: t("Never"), value: 999999 },
  ];

  const save = async () => {
    await api.setAutoLockTimeout(selected);
    setSaved(true);
    setTimeout(onDone, 800);
  };

  return (
    <div className="space-y-3 fade-in">
      {OPTIONS.map((o) => (
        <button
          key={o.value}
          onClick={() => setSelected(o.value)}
          className={`w-full flex items-center justify-between px-4 py-3 rounded-xl border
 text-sm transition-all
 ${
   selected === o.value
     ? "bg-vault-accent/10 border-vault-accent/40 text-vault-accent"
     : "bg-vault-surface border-vault-border text-vault-text hover:border-vault-accent/30"
 }`}
        >
          {o.label}
          {selected === o.value && <IconCheck className="w-4 h-4" />}
        </button>
      ))}

      <button
        onClick={save}
        className="w-full bg-vault-accent hover:bg-vault-accent/90 text-on-accent
 rounded-xl py-3 text-sm font-medium mt-2 flex items-center justify-center gap-2"
      >
        {saved ? (
          <>
            <IconCheck className="w-4 h-4" /> {t("Saved")}
          </>
        ) : (
          t("Save")
        )}
      </button>
    </div>
  );
}

// Helpers

function Section({
  label,
  children,
}: {
  label: string;
  children: React.ReactNode;
}) {
  return (
    <div>
      <p className="text-xs text-vault-muted uppercase tracking-widest px-1 mb-2">
        {label}
      </p>
      <div className="bg-vault-surface border border-vault-border rounded-xl overflow-hidden divide-y divide-vault-border">
        {children}
      </div>
    </div>
  );
}

function SettingsRow({
  icon,
  label,
  sublabel,
  onClick,
}: {
  icon: React.ReactNode;
  label: string;
  sublabel: string;
  onClick: () => void;
}) {
  return (
    <button
      onClick={onClick}
      className="w-full flex items-center gap-3 px-4 py-3 hover:bg-vault-card/50 transition-colors text-start"
    >
      <span className="text-vault-muted">{icon}</span>
      <div className="flex-1">
        <p className="text-sm text-vault-text">{label}</p>
        <p className="text-xs text-vault-muted">{sublabel}</p>
      </div>
      <IconChevronRight className="w-4 h-4 text-vault-muted rtl:rotate-180" />
    </button>
  );
}

function InfoRow({
  label,
  value,
  mono = true,
}: {
  label: string;
  value: string;
  mono?: boolean;
}) {
  return (
    <div className="flex items-center justify-between gap-4">
      <span className="text-xs text-vault-muted">{label}</span>
      <span
        className={`text-xs text-vault-text text-end ${mono ? "font-mono" : ""}`}
      >
        {value}
      </span>
    </div>
  );
}

function AboutPanel() {
  const { t, lang } = useI18n();
  const [version, setVersion] = useState(APP_VERSION);

  useEffect(() => {
    api
      .appVersion()
      .then((value) => {
        if (value) setVersion(value);
      })
      .catch(() => {});
  }, []);

  return (
    <div className="px-4 py-4 space-y-4">
      <div className="space-y-1.5">
        <p className="text-sm font-medium text-vault-text">Mithrad</p>
        <p className="text-xs text-vault-muted leading-relaxed">
          {t(
            "Mithrad is an offline password manager. It keeps logins, cards, notes, keys and one-time codes in encrypted vaults on your own device. Three access tiers, emergency recovery and tools for use under pressure are built in. There is no cloud, no account and no telemetry, so it works the same on a plane, on a restricted network or with the internet switched off.",
          )}
        </p>
      </div>

      <div className="space-y-1.5">
        <InfoRow label={t("Version")} value={version} />
        <InfoRow
          label={t("First published")}
          value={formatReleaseDate(FIRST_PUBLISHED, lang)}
          mono={false}
        />
        <InfoRow
          label={t("Last updated")}
          value={formatReleaseDate(BUILD_DATE, lang)}
          mono={false}
        />
      </div>

      <p className="text-xs text-vault-muted leading-relaxed border-t border-vault-border pt-3">
        {t(
          "Developed by Mohsen Jafari (mh3n.com) from DAHGAN (dahgan.com).",
        )}
      </p>
    </div>
  );
}

// Vault fingerprint phrase
// A 5-word phrase derived deterministically from the unlocked master key,
// shown so the user can visually confirm two devices/backups represent the
// same vault, without ever comparing raw key bytes. Re-derived fresh every
// time this panel opens; nothing is cached or stored.

function VaultFingerprintRow() {
  const [phrase, setPhrase] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [revealed, setRevealed] = useState(false);
  const { t } = useI18n();

  useEffect(() => {
    setLoading(true);
    api
      .vaultFingerprintPhrase()
      .then(setPhrase)
      .catch((e) => setError(String(e)))
      .finally(() => setLoading(false));
  }, []);

  return (
    <div className="px-4 py-3 space-y-2">
      <p className="text-xs text-vault-muted leading-relaxed">
        {t("A short phrase derived from your vault master key. Compare it across devices or backups to confirm they hold the")}{" "}
        <span className="text-vault-text">{t("same vault")}</span>
        {t(", without ever comparing the key itself.")}
      </p>

      {loading && <p className="text-xs text-vault-muted">{t("Deriving...")}</p>}

      {error && <p className="text-xs text-vault-danger">{error}</p>}

      {phrase && (
        <button
          onClick={() => setRevealed((v) => !v)}
          className="w-full flex items-center justify-between gap-3 bg-vault-card border border-vault-border
 rounded-xl px-3 py-2.5 hover:border-vault-accent/30 transition-colors text-start"
        >
          <span
            className={`font-mono text-sm tracking-wide ${revealed ? "text-vault-accent" : "text-vault-muted blur-sm select-none"}`}
          >
            {phrase}
          </span>
          <span className="text-xs text-vault-muted shrink-0">
            {revealed ? (
              <IconEyeOff className="w-3.5 h-3.5" />
            ) : (
              <IconEye className="w-3.5 h-3.5" />
            )}
          </span>
        </button>
      )}
    </div>
  );
}

function PwField({
  label,
  value,
  show,
  onChange,
  onToggle,
}: {
  label: string;
  value: string;
  show: boolean;
  onChange: (v: string) => void;
  onToggle: () => void;
}) {
  return (
    <div>
      <label className="text-xs text-vault-muted uppercase tracking-widest block mb-2">
        {label}
      </label>
      <div className="relative">
        <input
          type={show ? "text" : "password"}
          value={value}
          onChange={(e) => onChange(e.target.value)}
          className="w-full bg-vault-surface border border-vault-border rounded-xl px-4 py-3 pe-10
 text-vault-text font-mono text-sm placeholder:text-vault-muted
 focus:border-vault-accent/60 focus:outline-none"
        />
        <button
          type="button"
          onClick={onToggle}
          className="absolute end-3 top-1/2 -translate-y-1/2 text-vault-muted hover:text-vault-text"
        >
          {show ? (
            <IconEyeOff className="w-4 h-4" />
          ) : (
            <IconEye className="w-4 h-4" />
          )}
        </button>
      </div>
    </div>
  );
}
