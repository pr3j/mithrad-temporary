// src/components/TrashScreen.tsx
// Recycle bin. Soft deleted entries live here until the user empties them.
//
// Available actions:
//   Restore: moves an entry back to its original tier, single or multi select
//   Delete forever: permanently removes one entry with a 3-pass wipe
//   Empty Trash: permanently deletes every trashed entry at once
//
// Nothing here touches plaintext passwords or secrets. The summaries returned
// by the Rust "list_trash" command carry only metadata (title, username, URL,
// tier, deletion timestamp). The encrypted blobs stay in the vault file.

import { useState, useEffect, useCallback } from "react";
import {
  IconAlertTriangle,
  IconArrowLeft,
  IconCheckSquare,
  IconClock,
  IconGlobe,
  IconKey,
  IconRotateCcw,
  IconShieldAlert,
  IconSquare,
  IconStar,
  IconTrash2,
} from "../lib/icons";
import { formatDistanceToNow } from "date-fns";
import { faIR as faLocale, de as deLocale } from "date-fns/locale";
import type { TrashSummary } from "../lib/tauri-bridge";
import * as api from "../lib/tauri-bridge";
import { useI18n } from "../lib/i18n";

interface Props {
  onBack: () => void;
}

export default function TrashScreen({ onBack }: Props) {
  const { t } = useI18n();
  const [items, setItems] = useState<TrashSummary[]>([]);
  const [loading, setLoading] = useState(true);
  const [selected, setSelected] = useState<Set<string>>(new Set());
  const [error, setError] = useState<string | null>(null);
  const [confirm, setConfirm] = useState<"none" | "selection" | "all">("none");
  const [working, setWorking] = useState(false);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      setItems(await api.listTrash());
    } catch (e: any) {
      setError(String(e));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  const toggleSelect = (id: string) =>
    setSelected((prev) => {
      const next = new Set(prev);
      next.has(id) ? next.delete(id) : next.add(id);
      return next;
    });

  const selectAll = () => setSelected(new Set(items.map((i) => i.id)));
  const clearSel = () => setSelected(new Set());
  const allSelected = selected.size === items.length && items.length > 0;

  const doRestore = async (ids: string[]) => {
    setWorking(true);
    try {
      await Promise.all(ids.map((id) => api.restoreFromTrash(id)));
      clearSel();
      await load();
    } catch (e: any) {
      setError(String(e));
    } finally {
      setWorking(false);
    }
  };

  const doDeleteForever = async (ids: string[]) => {
    setWorking(true);
    setConfirm("none");
    try {
      await Promise.all(ids.map((id) => api.deleteForever(id)));
      clearSel();
      await load();
    } catch (e: any) {
      setError(String(e));
    } finally {
      setWorking(false);
    }
  };

  const doEmptyTrash = async () => {
    setWorking(true);
    setConfirm("none");
    try {
      await api.emptyTrash();
      clearSel();
      await load();
    } catch (e: any) {
      setError(String(e));
    } finally {
      setWorking(false);
    }
  };

  const selectedList = Array.from(selected);
  const hasSelection = selected.size > 0;

  return (
    <div className="h-screen bg-vault-bg flex flex-col">
      {/* Header */}
      <header className="h-14 border-b border-vault-border flex items-center gap-3 px-5 bg-vault-surface shrink-0">
        <button
          onClick={onBack}
          className="text-vault-muted hover:text-vault-text transition-colors"
        >
          <IconArrowLeft className="w-5 h-5 rtl:rotate-180" />
        </button>
        <div className="flex items-center gap-2 flex-1">
          <IconTrash2 className="w-4 h-4 text-vault-muted" />
          <h1 className="text-sm font-semibold text-vault-text">{t("Trash")}</h1>
          {items.length > 0 && (
            <span className="text-xs bg-vault-card border border-vault-border text-vault-muted rounded-full px-2 py-0.5">
              {items.length}
            </span>
          )}
        </div>

        {/* Bulk controls */}
        {items.length > 0 && (
          <div className="flex items-center gap-2">
            <button
              onClick={allSelected ? clearSel : selectAll}
              className="flex items-center gap-1.5 text-xs text-vault-muted hover:text-vault-text
 bg-vault-card border border-vault-border rounded-lg px-3 py-1.5 transition-colors"
            >
              {allSelected ? (
                <IconCheckSquare className="w-3.5 h-3.5" />
              ) : (
                <IconSquare className="w-3.5 h-3.5" />
              )}
              {allSelected ? t("Deselect all") : t("Select all")}
            </button>

            {hasSelection && (
              <>
                <button
                  onClick={() => doRestore(selectedList)}
                  disabled={working}
                  className="flex items-center gap-1.5 text-xs text-vault-ok bg-vault-ok/5
 border border-vault-ok/20 hover:border-vault-ok/40 rounded-lg px-3 py-1.5
 transition-colors disabled:opacity-40"
                >
                  <IconRotateCcw className="w-3.5 h-3.5" />
                  {t("Restore ({count})", { count: selected.size })}
                </button>
                <button
                  onClick={() => setConfirm("selection")}
                  disabled={working}
                  className="flex items-center gap-1.5 text-xs text-vault-danger bg-vault-danger/5
 border border-vault-danger/20 hover:border-vault-danger/40 rounded-lg px-3 py-1.5
 transition-colors disabled:opacity-40"
                >
                  <IconTrash2 className="w-3.5 h-3.5" />
                  {t("Delete forever ({count})", { count: selected.size })}
                </button>
              </>
            )}

            {!hasSelection && (
              <button
                onClick={() => setConfirm("all")}
                disabled={working}
                className="flex items-center gap-1.5 text-xs text-vault-danger border border-vault-danger/30
 hover:bg-vault-danger/10 rounded-lg px-3 py-1.5 transition-colors disabled:opacity-40"
              >
                <IconAlertTriangle className="w-3.5 h-3.5" />
                {t("Empty Trash")}
              </button>
            )}
          </div>
        )}
      </header>

      {/* Confirm modal */}
      {confirm !== "none" && (
        <ConfirmModal
          count={confirm === "all" ? items.length : selected.size}
          isAll={confirm === "all"}
          onCancel={() => setConfirm("none")}
          onConfirm={() =>
            confirm === "all" ? doEmptyTrash() : doDeleteForever(selectedList)
          }
        />
      )}

      {/* Error banner */}
      {error && (
        <div
          className="mx-5 mt-3 flex items-center gap-2 px-4 py-3 rounded-xl border border-vault-danger/30
 bg-vault-danger/5 text-vault-danger text-xs fade-in"
        >
          <IconAlertTriangle className="w-4 h-4 shrink-0" />
          {error}
          <button onClick={() => setError(null)} className="ms-auto underline">
            {t("Dismiss")}
          </button>
        </div>
      )}

      {/* Explainer bar */}
      <div className="mx-5 mt-4 px-4 py-3 rounded-xl bg-vault-surface border border-vault-border text-xs text-vault-muted">
        {t(
          "Items in Trash are still fully encrypted inside your vault file and hidden from the normal vault view. Permanent deletion wipes each entry's encrypted bytes with a 3-pass overwrite, so it cannot be recovered.",
        )}
      </div>

      {/* Entry list */}
      <div className="flex-1 overflow-y-auto p-5 pt-4">
        {loading && (
          <div className="flex items-center justify-center h-32">
            <span className="w-5 h-5 border-2 border-vault-muted border-t-vault-accent rounded-full animate-spin" />
          </div>
        )}

        {!loading && items.length === 0 && (
          <div className="flex flex-col items-center justify-center h-48 text-vault-muted gap-3">
            <IconTrash2 className="w-10 h-10 opacity-20" />
            <p className="text-sm">{t("Trash is empty")}</p>
          </div>
        )}

        {!loading && items.length > 0 && (
          <div className="max-w-2xl mx-auto space-y-2">
            {items.map((item) => (
              <TrashCard
                key={item.id}
                item={item}
                isSelected={selected.has(item.id)}
                onToggleSelect={() => toggleSelect(item.id)}
                onRestore={() => doRestore([item.id])}
                onSingleForever={() => {
                  // Select just this one item, then open the confirm modal.
                  setSelected(new Set([item.id]));
                  setConfirm("selection");
                }}
                working={working}
              />
            ))}
          </div>
        )}
      </div>
    </div>
  );
}

// TrashCard

function TrashCard({
  item,
  isSelected,
  onToggleSelect,
  onRestore,
  onSingleForever,
  working,
}: {
  item: TrashSummary;
  isSelected: boolean;
  onToggleSelect: () => void;
  onRestore: () => void;
  onSingleForever: () => void;
  working: boolean;
}) {
  const { lang, t } = useI18n();
  const tierDot: Record<string, string> = {
    low: "bg-vault-low",
    mid: "bg-vault-mid",
    high: "bg-vault-high",
  };
  const tierLabel: Record<string, string> = {
    low: "text-vault-low",
    mid: "text-vault-mid",
    high: "text-vault-high",
  };
  const tierName: Record<string, string> = {
    low: "Low",
    mid: "Mid",
    high: "High",
  };
  const deletedAgo = formatDistanceToNow(new Date(item.deleted_at * 1000), {
    addSuffix: true,
    locale: lang === "fa" ? faLocale : lang === "de" ? deLocale : undefined,
  });

  return (
    <div
      className={`flex items-start gap-3 bg-vault-surface border rounded-xl p-4 transition-all
 ${isSelected ? "border-vault-danger/40 bg-vault-danger/5" : "border-vault-border hover:border-vault-border/60"}`}
    >
      <button
        onClick={onToggleSelect}
        className="mt-0.5 text-vault-muted hover:text-vault-text transition-colors shrink-0"
      >
        {isSelected ? (
          <IconCheckSquare className="w-4 h-4 text-vault-danger" />
        ) : (
          <IconSquare className="w-4 h-4" />
        )}
      </button>

      <div className="flex-1 min-w-0">
        <div className="flex items-center gap-2 mb-1 flex-wrap">
          <span
            className={`w-1.5 h-1.5 rounded-full shrink-0 ${tierDot[item.tier]}`}
          />
          <p className="font-medium text-vault-text text-sm truncate">
            {item.title}
          </p>
          {item.favorite && (
            <IconStar className="w-3 h-3 text-vault-warn fill-vault-warn shrink-0" />
          )}
          {item.has_totp && (
            <span className="text-xs border border-vault-ok/20 text-vault-ok bg-vault-ok/10 rounded px-1.5 py-0.5 shrink-0">
              2FA
            </span>
          )}
          <span
            className={`ms-auto text-xs font-mono shrink-0 ${tierLabel[item.tier]}`}
          >
            {t(tierName[item.tier] ?? item.tier)}
          </span>
        </div>
        <div className="flex items-center gap-3 text-xs text-vault-muted min-w-0">
          {item.username && (
            <span className="flex items-center gap-1 truncate min-w-0">
              <IconKey className="w-3 h-3 shrink-0" />
              <span className="truncate">{item.username}</span>
            </span>
          )}
          {item.url && (
            <span className="flex items-center gap-1 truncate min-w-0">
              <IconGlobe className="w-3 h-3 shrink-0" />
              <span className="truncate">
                {item.url.replace(/^https?:\/\//, "")}
              </span>
            </span>
          )}
        </div>
        <div className="flex items-center gap-1 mt-1.5 text-xs text-vault-muted">
          <IconClock className="w-3 h-3" />
          {t("Deleted {when}", { when: deletedAgo })}
        </div>
      </div>

      <div className="flex items-center gap-1.5 shrink-0 ms-2">
        <button
          onClick={onRestore}
          disabled={working}
          title={t("Restore to vault")}
          className="flex items-center gap-1 text-xs text-vault-ok bg-vault-ok/5
 border border-vault-ok/20 hover:border-vault-ok/40 rounded-lg px-2.5 py-1.5
 transition-colors disabled:opacity-40"
        >
          <IconRotateCcw className="w-3.5 h-3.5" />
          {t("Restore")}
        </button>
        <button
          onClick={onSingleForever}
          disabled={working}
          title={t("Delete permanently (irrecoverable)")}
          className="text-vault-muted hover:text-vault-danger border border-vault-border
 hover:border-vault-danger/30 rounded-lg p-1.5 transition-colors disabled:opacity-40"
        >
          <IconTrash2 className="w-3.5 h-3.5" />
        </button>
      </div>
    </div>
  );
}

// Confirm modal

function ConfirmModal({
  count,
  isAll,
  onCancel,
  onConfirm,
}: {
  count: number;
  isAll: boolean;
  onCancel: () => void;
  onConfirm: () => void;
}) {
  const { t } = useI18n();
  return (
    <div className="fixed inset-0 bg-black/60 backdrop-blur-sm flex items-center justify-center z-50 fade-in">
      <div className="bg-vault-surface border border-vault-danger/30 rounded-2xl p-6 max-w-sm w-full mx-4 shadow-2xl">
        <div className="flex items-center gap-3 mb-4">
          <div
            className="w-10 h-10 rounded-full bg-vault-danger/10 border border-vault-danger/30
 flex items-center justify-center shrink-0"
          >
            <IconShieldAlert className="w-5 h-5 text-vault-danger" />
          </div>
          <div>
            <h2 className="text-sm font-semibold text-vault-text">
              {isAll
                ? t("Empty Trash?")
                : t("Delete {count} items forever?", { count })}
            </h2>
            <p className="text-xs text-vault-muted mt-0.5">
              {t("This cannot be undone.")}
            </p>
          </div>
        </div>

        <p className="text-xs text-vault-muted bg-vault-card border border-vault-border rounded-xl px-4 py-3 mb-5">
          {isAll
            ? t(
                "All {count} items in the Trash will be permanently erased. Each entry's encrypted data is overwritten with a 3-pass wipe before removal, so there is no way to recover them afterward.",
                { count },
              )
            : t(
                "{count} items will be permanently erased. Each entry's encrypted data is overwritten with a 3-pass wipe before removal, so there is no way to recover them afterward.",
                { count },
              )}
        </p>

        <div className="flex gap-3">
          <button
            onClick={onCancel}
            className="flex-1 bg-vault-card border border-vault-border text-vault-muted
 hover:text-vault-text rounded-xl py-2.5 text-sm transition-colors"
          >
            {t("Cancel")}
          </button>
          <button
            onClick={onConfirm}
            className="flex-1 bg-vault-danger/20 hover:bg-vault-danger/30 border border-vault-danger/50
 text-vault-danger font-semibold rounded-xl py-2.5 text-sm transition-colors"
          >
            {isAll ? t("Empty Trash") : t("Delete Forever")}
          </button>
        </div>
      </div>
    </div>
  );
}
