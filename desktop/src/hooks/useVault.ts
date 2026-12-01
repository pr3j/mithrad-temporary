import { useState, useCallback, useEffect } from "react";
import { listen } from "@tauri-apps/api/event";
import * as api from "../lib/tauri-bridge";
import type {
  EntrySummary,
  Tier,
  NewEntryRequest,
  StepInfo,
  EntryKind,
} from "../lib/tauri-bridge";

export type AppScreen =
  | "unlock"
  | "setup"
  | "vault"
  | "add-entry"
  | "view-entry"
  | "generator"
  | "security-report"
  | "settings"
  | "trash"
  | "import-export";

/** Why the currently-selected tier's entries aren't shown right now. */
export type TierAccessBlock =
  | { kind: "pin" }
  | { kind: "travel" }
  | { kind: "time_window"; start_minute: number; end_minute: number };

interface VaultState {
  screen: AppScreen;
  activeTier: Tier;
  entries: EntrySummary[];
  selectedEntry: EntrySummary | null;
  loading: boolean;
  error: string | null;
  hasVault: boolean;
  trashCount: number;
  /** Set while a multi-step unlock is in progress, the next auth-chain step
   * the user must answer (pattern, security question, or extra password).
   * Null once fully unlocked or before the first password is submitted. */
  pendingAuthStep: StepInfo | null;
  /** Set when the active tier is currently inaccessible due to a parental
   * control / travel mode restriction. The vault stays unlocked, only this
   * one tier's contents are withheld until the restriction clears. */
  tierAccessBlock: TierAccessBlock | null;
  /** The entry kind selected in the type picker, passed to EntryForm. */
  pendingKind: EntryKind;
  /** Hidden-vault mode (a wrong password with a reveal gesture configured
   * was entered): the session is a fresh, fully-locked, empty decoy vault
   * and the REAL vault is hidden untouched on disk. Only the secret
   * gesture (or the real password) in the unlock field restores it. */
  hiddenSession: boolean;
}

/** Screens that only exist inside an unlocked vault session. Navigation
 * into any of them from outside a vault session is refused by go(),
 * this is the lock-side gate that stops the native menu (Settings,
 * Generator, Security Report, Import/Export, ...) from walking into
 * vault-only screens before the unlock chain has been answered. */
const VAULT_SCREENS: ReadonlySet<AppScreen> = new Set<AppScreen>([
  "vault",
  "add-entry",
  "view-entry",
  "generator",
  "security-report",
  "settings",
  "trash",
  "import-export",
]);

/** A command can lose the race against the idle monitor: the vault locks and
 * this call returns "Vault locked". That transition is already handled by the
 * vault-locked listener, so surfacing it as an error would paint a scary
 * banner on the unlock screen for something that worked as designed. */
function isLockedError(e: unknown): boolean {
  const msg = String(e);
  return msg.includes("Vault locked") || msg.includes("Auto-locked");
}

export function useVault() {
  const [state, setState] = useState<VaultState>({
    screen: "unlock",
    activeTier: "mid",
    entries: [],
    selectedEntry: null,
    loading: false,
    error: null,
    hasVault: false,
    trashCount: 0,
    pendingAuthStep: null,
    tierAccessBlock: null,
    pendingKind: "login",
    hiddenSession: false,
  });

  const setError = (error: string | null) =>
    setState((s) => ({ ...s, error, loading: false }));
  const setLoading = (loading: boolean) => setState((s) => ({ ...s, loading }));

  /** The single navigation choke point. Two gates:
   * 1. Hidden-mode decoy: navigation collapses to the decoy vault screen
   * itself, nothing else (settings, tools, import/export...) is
   * reachable until the reveal gesture restores the real vault.
   * 2. Locked: the native menu must not be able to walk into vault-only
   * screens before the unlock chain has been answered. (Zoom, theme
   * cycling and reload never go through here, they don't navigate.) */
  const go = (screen: AppScreen) =>
    setState((s) => {
      if (s.hiddenSession && screen !== "vault") return s;
      if (!VAULT_SCREENS.has(s.screen) && VAULT_SCREENS.has(screen)) return s;
      return { ...s, screen, error: null };
    });
  const goAddEntry = (kind: EntryKind) =>
    setState((s) => ({
      ...s,
      screen: "add-entry",
      pendingKind: kind,
      error: null,
    }));

  // Check vault existence on mount
  useEffect(() => {
    api.vaultExists().then((hasVault) => {
      setState((s) => ({
        ...s,
        hasVault,
        screen: hasVault ? "unlock" : "setup",
      }));
    });
  }, []);

  // If the vault file disappears while we're sitting on the unlock screen
  // (panic wipe, duress wipe fired from the tray, manual deletion, factory
  // reset...), the login screen can never succeed, it would just error with
  // "Cannot read vault file" forever. Poll cheaply and drop to the
  // first-launch setup screen instead. Only the unlock screen polls: an
  // unlocked session losing its file is a different (save-error) situation.
  useEffect(() => {
    if (state.screen !== "unlock") return;
    const t = setInterval(() => {
      api
        .vaultExists()
        .then((exists) => {
          if (!exists) {
            setState((s) =>
              s.screen === "unlock"
                ? {
                    ...s,
                    screen: "setup",
                    hasVault: false,
                    entries: [],
                    selectedEntry: null,
                    trashCount: 0,
                    pendingAuthStep: null,
                    hiddenSession: false,
                  }
                : s,
            );
          }
        })
        .catch(() => {});
    }, 4000);
    return () => clearInterval(t);
  }, [state.screen]);

  // Listen for vault-locked events emitted by Rust (tray lock, close-to-tray,
  // menu lock, idle timeout). The idle timeout used to only make commands fail
  // with "Auto-locked" while the UI stayed on a broken vault screen; the Rust
  // monitor now emits this event the moment the timeout elapses, and this
  // handler is what actually moves the user back to the unlock screen.
  useEffect(() => {
    const unlisten = listen("vault-locked", () => {
      setState((s) => ({
        ...s,
        screen: "unlock",
        entries: [],
        selectedEntry: null,
        trashCount: 0,
        pendingAuthStep: null,
        hiddenSession: false,
        error: null,
        loading: false,
        tierAccessBlock: null,
      }));
    });
    return () => {
      unlisten.then((fn) => fn());
    };
  }, []);

  /** Called after switch_vault, locks state and shows the unlock screen. */
  const vaultSwitched = useCallback(() => {
    setState((s) => ({
      ...s,
      screen: "unlock",
      entries: [],
      selectedEntry: null,
      pendingAuthStep: null,
      tierAccessBlock: null,
      trashCount: 0,
      hiddenSession: false,
    }));
  }, []);
  const refreshTrashCount = useCallback(async () => {
    try {
      const count = await api.trashCount();
      setState((s) => ({ ...s, trashCount: count }));
    } catch {}
  }, []);

  // Shared "we're now fully unlocked" finisher, loads entries and switches screens.
  const finishUnlock = useCallback(async (tier: Tier) => {
    const [entries, trashCount] = await Promise.all([
      api.listEntries(tier),
      api.trashCount(),
    ]);
    setState((s) => ({
      ...s,
      screen: "vault",
      entries,
      loading: false,
      error: null,
      trashCount,
      pendingAuthStep: null,
    }));
    // Best-effort: silently run a scheduled backup if one is due. Never
    // blocks the unlock flow or surfaces errors to the user.
    api.checkAndRunScheduledBackup().catch(() => {});
  }, []);

  const vaultCreated = useCallback(async () => {
    setLoading(true);
    try {
      const [entries, trashCount] = await Promise.all([
        api.listEntries("mid"),
        api.trashCount(),
      ]);
      setState((s) => ({
        ...s,
        screen: "vault",
        activeTier: "mid",
        entries,
        loading: false,
        error: null,
        hasVault: true,
        trashCount,
        pendingAuthStep: null,
      }));
    } catch (e: any) {
      setError(e.toString());
    }
  }, []);

  const unlock = useCallback(
    async (password: string) => {
      setLoading(true);
      try {
        const progress = await api.unlockVault(password);
        if (progress.wiped) {
          // The duress suffix fired: the real vault (and every shadow of it)
          // was permanently deleted and a brand-new empty vault was created
          // in its place. From the user's perspective Mithrad has been reset
          //, show the first-launch setup flow.
          setState((s) => ({
            ...s,
            screen: "setup",
            hasVault: false,
            entries: [],
            selectedEntry: null,
            trashCount: 0,
            pendingAuthStep: null,
            loading: false,
            error: null,
            hiddenSession: false,
          }));
        } else if (progress.hidden) {
          // Wrong password while a reveal gesture is configured. The backend
          // has swapped the session to a fresh, fully-locked, empty decoy
          // vault; the real vault is hidden untouched on disk. Deliberately
          // NOT shown as an error, to anyone watching, this must be
          // indistinguishable from an ordinary (empty) vault opening. The
          // only way back to the real data is the secret gesture (or the
          // real password) typed into the unlock field.
          setState((s) => ({
            ...s,
            screen: "vault",
            entries: [],
            selectedEntry: null,
            trashCount: 0,
            pendingAuthStep: null,
            loading: false,
            error: null,
            hiddenSession: true,
          }));
        } else if (progress.fully_unlocked) {
          await finishUnlock(state.activeTier);
        } else {
          // More steps needed, stay on the unlock screen, but now showing
          // the next factor (pattern / security question / extra password).
          setState((s) => ({
            ...s,
            loading: false,
            error: null,
            pendingAuthStep: progress.next_step,
          }));
        }
      } catch (e: any) {
        setError(e.toString());
      }
    },
    [state.activeTier, finishUnlock],
  );

  /** Submit the answer for the currently-pending auth-chain step. */
  const submitAuthStep = useCallback(
    async (answer: string) => {
      setLoading(true);
      try {
        const progress = await api.verifyAuthStep(answer);
        if (progress.fully_unlocked) {
          await finishUnlock(state.activeTier);
        } else {
          setState((s) => ({
            ...s,
            loading: false,
            error: null,
            pendingAuthStep: progress.next_step,
          }));
        }
      } catch (e: any) {
        setError(e.toString());
      }
    },
    [state.activeTier, finishUnlock],
  );

  /** Called after a successful emergency-shares recovery, the vault is
   * already fully unlocked in Rust at this point with a fresh password. */
  const recoveryCompleted = useCallback(async () => {
    setLoading(true);
    try {
      await finishUnlock("mid");
    } catch (e: any) {
      setError(e.toString());
    }
  }, [finishUnlock]);

  const lock = useCallback(async () => {
    await api.lockVault();
    setState((s) => ({
      ...s,
      screen: "unlock",
      entries: [],
      selectedEntry: null,
      pendingAuthStep: null,
      hiddenSession: false,
    }));
  }, []);

  /** Called after a factory reset (File -> Factory Reset...): the confirm
   * modal has already invoked the backend, which deleted the vault file
   * and every trace of it. Drop the UI to the first-launch create-vault
   * screen. */
  const factoryResetCompleted = useCallback(() => {
    setState((s) => ({
      ...s,
      screen: "setup",
      hasVault: false,
      activeTier: "mid",
      entries: [],
      selectedEntry: null,
      trashCount: 0,
      pendingAuthStep: null,
      tierAccessBlock: null,
      hiddenSession: false,
    }));
  }, []);

  /** Called after the duress suffix fired: the backend deleted the real
   * vault (and every shadow of it) and opened a brand-new empty vault in
   * its place. Reset the UI to the first-launch setup flow, from the
   * user's perspective Mithrad has simply been reset. */
  const wipeCompleted = useCallback(() => {
    setState((s) => ({
      ...s,
      screen: "setup",
      entries: [],
      selectedEntry: null,
      trashCount: 0,
      pendingAuthStep: null,
      tierAccessBlock: null,
      hasVault: false,
      hiddenSession: false,
    }));
  }, []);

  const loadTier = useCallback(async (tier: Tier) => {
    setLoading(true);
    try {
      const entries = await api.listEntries(tier);
      setState((s) => ({
        ...s,
        activeTier: tier,
        entries,
        loading: false,
        tierAccessBlock: null,
      }));
    } catch (e: any) {
      if (isLockedError(e)) {
        setState((s) => ({ ...s, loading: false }));
        return;
      }
      const parsed = api.parseTierAccessError(e.toString());
      if (parsed) {
        // Tier is blocked by a parental-control/travel-mode rule, switch the
        // active tab so the UI highlights it, but show the block prompt
        // instead of a generic error (and instead of stale entries).
        setState((s) => ({
          ...s,
          activeTier: tier,
          entries: [],
          loading: false,
          error: null,
          tierAccessBlock: parsed,
        }));
      } else {
        setError(e.toString());
      }
    }
  }, []);

  /** Submit a tier's quick PIN to clear a "pin" tierAccessBlock and reload it. */
  const submitTierPin = useCallback(
    async (tier: Tier, pin: string): Promise<boolean> => {
      try {
        const ok = await api.verifyTierPin(tier, pin);
        if (ok) {
          await loadTier(tier);
        }
        return ok;
      } catch {
        return false;
      }
    },
    [loadTier],
  );

  const refreshEntries = useCallback(
    async (tier?: Tier) => {
      try {
        const t = tier ?? state.activeTier;
        const entries = await api.listEntries(t);
        setState((s) => {
          // Keep the currently-selected entry's data fresh too, so inline
          // edits made from EntryDetail (notes, folder, favorite, etc.) are
          // reflected immediately without requiring the user to navigate
          // back to the list and re-select the entry.
          const updatedSelected = s.selectedEntry
            ? (entries.find((e) => e.id === s.selectedEntry!.id) ??
              s.selectedEntry)
            : s.selectedEntry;
          return { ...s, entries, selectedEntry: updatedSelected };
        });
      } catch {}
    },
    [state.activeTier],
  );

  const addEntry = useCallback(
    async (req: NewEntryRequest) => {
      setLoading(true);
      try {
        await api.addEntry(req);
        const entries = await api.listEntries(state.activeTier);
        setState((s) => ({ ...s, entries, screen: "vault", loading: false }));
      } catch (e: any) {
        if (isLockedError(e)) {
          setState((s) => ({ ...s, loading: false }));
          return;
        }
        setError(e.toString());
      }
    },
    [state.activeTier],
  );

  const deleteEntry = useCallback(
    async (id: string) => {
      setLoading(true);
      try {
        await api.deleteEntry(id);
        const [entries, trashCount] = await Promise.all([
          api.listEntries(state.activeTier),
          api.trashCount(),
        ]);
        setState((s) => ({
          ...s,
          entries,
          loading: false,
          selectedEntry: null,
          screen: "vault",
          trashCount,
        }));
      } catch (e: any) {
        if (isLockedError(e)) {
          setState((s) => ({ ...s, loading: false }));
          return;
        }
        setError(e.toString());
      }
    },
    [state.activeTier],
  );

  const selectEntry = useCallback((entry: EntrySummary | null) => {
    setState((s) => ({
      ...s,
      selectedEntry: entry,
      screen: entry ? "view-entry" : "vault",
    }));
  }, []);

  const toggleFavorite = useCallback(
    async (id: string) => {
      try {
        await api.toggleFavorite(id);
        await refreshEntries();
        // Update selected entry if it's the one toggled
        setState((s) => {
          if (s.selectedEntry?.id === id) {
            const updated = s.entries.find((e) => e.id === id);
            return { ...s, selectedEntry: updated ?? s.selectedEntry };
          }
          return s;
        });
      } catch {}
    },
    [refreshEntries],
  );

  const togglePinned = useCallback(
    async (id: string) => {
      try {
        await api.togglePinned(id);
        await refreshEntries();
        setState((s) => {
          if (s.selectedEntry?.id === id) {
            const updated = s.entries.find((e) => e.id === id);
            return { ...s, selectedEntry: updated ?? s.selectedEntry };
          }
          return s;
        });
      } catch {}
    },
    [refreshEntries],
  );

  return {
    ...state,
    go,
    goAddEntry,
    unlock,
    submitAuthStep,
    recoveryCompleted,
    lock,
    wipeCompleted,
    factoryResetCompleted,
    loadTier,
    submitTierPin,
    addEntry,
    deleteEntry,
    selectEntry,
    toggleFavorite,
    togglePinned,
    refreshEntries,
    vaultCreated,
    setError,
    refreshTrashCount,
    vaultSwitched,
  };
}
