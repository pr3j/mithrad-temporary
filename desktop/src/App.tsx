// src/App.tsx
import { useState, useEffect, useCallback } from "react";
import { listen } from "@tauri-apps/api/event";
import { useVault } from "./hooks/useVault";
import { useTheme } from "./hooks/useTheme";
import UnlockScreen from "./components/UnlockScreen";
import SetupScreen from "./components/SetupScreen";
import VaultView from "./components/VaultView";
import EntryForm from "./components/EntryForm";
import EntryDetail from "./components/EntryDetail";
import PanicConfirm from "./components/PanicConfirm";
import FactoryResetConfirm from "./components/FactoryResetConfirm";
import PasswordGeneratorScreen from "./components/PasswordGeneratorScreen";
import SecurityReportScreen from "./components/SecurityReportScreen";
import SettingsScreen from "./components/SettingsScreen";
import TrashScreen from "./components/TrashScreen";
import ImportExportScreen from "./components/ImportExportScreen";
import RecoveryScreen from "./components/RecoveryScreen";
import LicenseScreen from "./components/LicenseScreen";
import { LogoIcon } from "./components/LogoIcon";
import * as api from "./lib/tauri-bridge";

// Zoom / theme helpers

const ZOOM_STEP = 0.1;
const ZOOM_MIN = 0.5;
const ZOOM_MAX = 2.0;
const ZOOM_KEY = "mithrad_zoom";

function applyZoom(z: number) {
  const clamped = Math.max(ZOOM_MIN, Math.min(ZOOM_MAX, z));
  document.documentElement.style.fontSize = `${clamped * 100}%`;
  localStorage.setItem(ZOOM_KEY, String(clamped));
  return clamped;
}

function initialZoom(): number {
  const stored = parseFloat(localStorage.getItem(ZOOM_KEY) ?? "1");
  return isFinite(stored) ? stored : 1;
}

// App

export default function App() {
  const vault = useVault();
  const { themes, cycleTheme, currentThemeName } = useTheme();
  const [showPanic, setShowPanic] = useState(false);
  const [showFactoryReset, setShowFactoryReset] = useState(false);
  const [showRecovery, setShowRecovery] = useState(false);
  const [zoom, setZoom] = useState(initialZoom);
  const [license, setLicense] = useState<api.LicenseStatus | null>(null);
  const [licenseChecked, setLicenseChecked] = useState(false);

  // A valid license file is required before any vault screen can render. The
  // Rust side enforces the same gate on every vault command.
  useEffect(() => {
    let cancelled = false;
    api
      .licenseStatus()
      .then((status) => {
        if (!cancelled) setLicense(status);
      })
      .catch(() => {
        if (!cancelled) setLicense(null);
      })
      .finally(() => {
        if (!cancelled) setLicenseChecked(true);
      });
    return () => {
      cancelled = true;
    };
  }, []);

  // Apply zoom on mount + whenever it changes
  useEffect(() => {
    applyZoom(zoom);
  }, [zoom]);

  const adjustZoom = useCallback((delta: number) => {
    setZoom((prev) => applyZoom(prev + delta));
  }, []);

  const resetZoom = useCallback(() => {
    setZoom(applyZoom(1));
  }, []);

  // Idle timer heartbeat
  // Search filtering and tier switching happen entirely in the webview, so
  // they never reach a Rust command and never reset the idle clock. Pinging
  // on real input keeps the vault unlocked while the user is working, and
  // lets the Rust monitor lock it proactively once input genuinely stops.
  useEffect(() => {
    if (
      vault.screen === "unlock" ||
      vault.screen === "setup" ||
      vault.hiddenSession
    )
      return;

    let lastPing = 0;
    const ping = () => {
      const now = Date.now();
      if (now - lastPing < 10_000) return;
      lastPing = now;
      api.recordActivity().catch(() => {});
    };
    const events = ["pointerdown", "keydown", "wheel"] as const;
    events.forEach((e) => window.addEventListener(e, ping, { passive: true }));
    return () =>
      events.forEach((e) => window.removeEventListener(e, ping));
  }, [vault.screen, vault.hiddenSession]);

  // Menu event dispatcher (forwarded from Rust's on_menu_event)
  // Also handles keyboard shortcuts that are easier to catch in the web layer
  // than as native OS accelerators (zoom, search focus).
  useEffect(() => {
    // Vault-only navigation must be impossible while the unlock chain is
    // unanswered (or while a hidden-mode decoy vault is showing): the menu
    // items below only act when a real vault session is on screen.
    // useVault.go() enforces the same gate as a backstop, but the check
    // here keeps the intent obvious and avoids no-op state churn.
    const inVaultSession =
      vault.screen !== "unlock" &&
      vault.screen !== "setup" &&
      !vault.hiddenSession;

    // Rust sends "menu" events for items that need frontend state
    const unlistenMenu = listen<string>("menu", (ev) => {
      const id = ev.payload;
      switch (id) {
        case "new_entry":
          if (inVaultSession && vault.screen === "vault")
            vault.goAddEntry("login");
          break;
        case "focus_search":
          document.querySelector<HTMLInputElement>("[data-search]")?.focus();
          break;
        case "open_generator":
        case "open_settings":
        case "open_security_report":
        case "open_change_password":
        case "open_about":
        case "troubleshoot":
          // All of these land on vault-only screens, refused while locked
          // or hidden (go() gates this too; this keeps the no-op explicit).
          if (inVaultSession)
            vault.go(
              id === "open_generator"
                ? "generator"
                : id === "open_security_report"
                  ? "security-report"
                  : "settings",
            );
          break;
        case "zoom_in":
          adjustZoom(ZOOM_STEP);
          break;
        case "zoom_out":
          adjustZoom(-ZOOM_STEP);
          break;
        case "zoom_reset":
          resetZoom();
          break;
        case "cycle_theme":
          cycleTheme();
          break;
        case "reload":
          // Lock and reload: zeroize in Rust, then hard-reload the webview
          api
            .lockVault()
            .then(() => window.location.reload())
            .catch(() => window.location.reload());
          break;
        case "factory_reset":
          setShowFactoryReset(true);
          break;
        case "copy_username":
          if (inVaultSession && vault.selectedEntry)
            api.copyUsername(vault.selectedEntry.id).catch(() => {});
          break;
        case "copy_password":
          if (inVaultSession && vault.selectedEntry)
            api.copyPassword(vault.selectedEntry.id).catch(() => {});
          break;
        case "copy_totp":
          if (inVaultSession && vault.selectedEntry)
            api.copyTotp(vault.selectedEntry.id).catch(() => {});
          break;
        case "import_export":
        case "save":
          // "save" shows import/export screen (file menu); auto-save is implicit
          if (inVaultSession) vault.go("import-export");
          break;
      }
    });

    // Keyboard shortcuts handled in the web layer
    const handleKey = (e: KeyboardEvent) => {
      const mod = e.ctrlKey || e.metaKey;
      if (!mod) return;

      if (e.key === "=" || e.key === "+") {
        e.preventDefault();
        adjustZoom(ZOOM_STEP);
      }
      if (e.key === "-") {
        e.preventDefault();
        adjustZoom(-ZOOM_STEP);
      }
      if (e.key === "0") {
        e.preventDefault();
        resetZoom();
      }

      // Escape handling is per-screen (see below)
    };

    // Global Escape: close-detail -> vault; in vault -> lock
    const handleEsc = (e: KeyboardEvent) => {
      if (e.key !== "Escape") return;
      if (vault.screen === "view-entry" || vault.screen === "add-entry") {
        vault.go("vault");
      } else if (vault.screen === "vault" && !vault.hiddenSession) {
        vault.lock();
      }
    };

    window.addEventListener("keydown", handleKey);
    window.addEventListener("keydown", handleEsc);
    return () => {
      unlistenMenu.then((fn) => fn());
      window.removeEventListener("keydown", handleKey);
      window.removeEventListener("keydown", handleEsc);
    };
  }, [vault, adjustZoom, resetZoom, cycleTheme]);

  const handlePanicDone = () => {
    setShowPanic(false);
    vault.go("unlock");
  };

  if (!licenseChecked) {
    return (
      <div className="min-h-screen bg-vault-bg flex items-center justify-center">
        <div className="w-14 h-14 rounded-2xl bg-vault-accent/10 border border-vault-accent/30 flex items-center justify-center overflow-hidden">
          <LogoIcon className="w-8 h-8 object-contain" />
        </div>
      </div>
    );
  }

  if (!license?.licensed) {
    return <LicenseScreen initial={license} onActivated={setLicense} />;
  }

  return (
    <>
      {/* Auth */}
      {vault.screen === "unlock" && !showRecovery && (
        <UnlockScreen
          onUnlock={vault.unlock}
          onSubmitStep={vault.submitAuthStep}
          pendingAuthStep={vault.pendingAuthStep}
          loading={vault.loading}
          error={vault.error}
          onOpenRecovery={() => setShowRecovery(true)}
        />
      )}

      {vault.screen === "unlock" && showRecovery && (
        <RecoveryScreen
          onBack={() => setShowRecovery(false)}
          onRecovered={() => {
            setShowRecovery(false);
            vault.recoveryCompleted();
          }}
        />
      )}

      {vault.screen === "setup" && <SetupScreen onDone={vault.vaultCreated} />}

      {/* Main vault */}
      {vault.screen === "vault" && (
        <VaultView
          entries={vault.entries}
          activeTier={vault.activeTier}
          loading={vault.loading}
          trashCount={vault.trashCount}
          onTierChange={vault.loadTier}
          onAddEntry={vault.goAddEntry}
          onSelectEntry={vault.selectEntry}
          onTogglePinned={vault.togglePinned}
          onLock={vault.lock}
          onPanic={() => setShowPanic(true)}
          onGenerator={() => vault.go("generator")}
          onReport={() => vault.go("security-report")}
          onSettings={() => vault.go("settings")}
          onTrash={() => vault.go("trash")}
          onImportExport={() => vault.go("import-export")}
          tierAccessBlock={vault.tierAccessBlock}
          onSubmitTierPin={vault.submitTierPin}
          hiddenMode={vault.hiddenSession}
        />
      )}

      {/* Entry screens */}
      {vault.screen === "add-entry" && (
        <EntryForm
          defaultTier={vault.activeTier}
          defaultKind={vault.pendingKind}
          onSave={vault.addEntry}
          onCancel={() => vault.go("vault")}
          loading={vault.loading}
        />
      )}

      {vault.screen === "view-entry" && vault.selectedEntry && (
        <EntryDetail
          entry={vault.selectedEntry}
          onBack={() => vault.go("vault")}
          onDelete={(id) => vault.deleteEntry(id)}
          onToggleFavorite={vault.toggleFavorite}
          onTogglePin={vault.togglePinned}
          onPasswordChanged={() => vault.refreshEntries()}
        />
      )}

      {/* Tools */}
      {vault.screen === "generator" && (
        <PasswordGeneratorScreen onBack={() => vault.go("vault")} />
      )}

      {vault.screen === "security-report" && (
        <SecurityReportScreen
          activeTier={vault.activeTier}
          onBack={() => vault.go("vault")}
        />
      )}

      {vault.screen === "settings" && (
        <SettingsScreen
          onBack={() => vault.go("vault")}
          onVaultSwitched={vault.vaultSwitched}
        />
      )}

      {vault.screen === "trash" && (
        <TrashScreen
          onBack={() => {
            vault.refreshTrashCount();
            vault.go("vault");
          }}
        />
      )}

      {vault.screen === "import-export" && (
        <ImportExportScreen onBack={() => vault.go("vault")} />
      )}

      {/* Panic modal */}
      {showPanic && (
        <PanicConfirm
          onCancel={() => setShowPanic(false)}
          onDone={handlePanicDone}
        />
      )}

      {/* Factory reset modal (File -> Factory Reset...) */}
      {showFactoryReset && (
        <FactoryResetConfirm
          onCancel={() => setShowFactoryReset(false)}
          onDone={() => {
            setShowFactoryReset(false);
            vault.factoryResetCompleted();
          }}
        />
      )}
    </>
  );
}
