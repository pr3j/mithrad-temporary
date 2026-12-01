// src/components/SyncConflictsPanel.tsx
//
// Reviews sync-Update conflicts flagged by the backend (see
// sync/apply.rs's ApplyResult::Conflict and main.rs's
// list_sync_conflicts/resolve_sync_conflict): an approved Update whose
// target entry had moved (a different updated_at) since the proposing
// device snapshotted it, so it was deliberately NOT applied. A human
// picks a side here instead of either device silently overwriting the
// other.
import { useState, useEffect, Fragment } from "react";
import {
  IconAlertTriangle,
  IconCheck,
  IconEye,
  IconEyeOff,
  IconX,
} from "../lib/icons";
import type {
  SyncConflictSummary,
  SyncEntryPayload,
} from "../lib/tauri-bridge";
import * as api from "../lib/tauri-bridge";
import { useI18n } from "../lib/i18n";

const FIELD_LABELS: [keyof SyncEntryPayload, string][] = [
  ["title", "Title"],
  ["username", "Username"],
  ["password", "Password"],
  ["url", "URL"],
  ["notes", "Notes"],
];

function fieldValue(
  payload: SyncEntryPayload,
  key: keyof SyncEntryPayload,
  empty: string,
): string {
  const v = payload[key];
  if (v === null || v === undefined) return empty;
  if (Array.isArray(v)) return v.length ? v.join(", ") : empty;
  return String(v);
}

export default function SyncConflictsPanel() {
  const { t } = useI18n();
  const [conflicts, setConflicts] = useState<SyncConflictSummary[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [resolving, setResolving] = useState<string | null>(null);
  const [revealed, setRevealed] = useState<Set<string>>(new Set());

  const load = async () => {
    setLoading(true);
    setError(null);
    try {
      setConflicts(await api.listSyncConflicts());
    } catch (e: any) {
      setError(String(e));
    }
    setLoading(false);
  };

  useEffect(() => {
    load();
  }, []);

  const resolve = async (itemId: string, keepIncoming: boolean) => {
    setResolving(itemId);
    try {
      await api.resolveSyncConflict(itemId, keepIncoming);
      setConflicts((prev) => prev.filter((c) => c.item_id !== itemId));
    } catch (e: any) {
      setError(String(e));
    }
    setResolving(null);
  };

  const toggleReveal = (itemId: string) => {
    setRevealed((prev) => {
      const next = new Set(prev);
      if (next.has(itemId)) next.delete(itemId);
      else next.add(itemId);
      return next;
    });
  };

  if (loading) {
    return (
      <div className="flex justify-center py-8">
        <span className="w-5 h-5 border-2 border-vault-muted border-t-vault-accent rounded-full animate-spin" />
      </div>
    );
  }

  return (
    <div className="space-y-4">
      <p className="text-xs text-vault-muted">
        {t(
          "These are approved edits from paired devices that couldn't be applied automatically because this device's copy had already changed since the edit was proposed. Pick which version to keep. The other one is discarded. A conflict in a tier that is not unlocked yet will not appear here. Unlock that tier and come back.",
        )}
      </p>

      {error && (
        <div className="bg-vault-danger/10 border border-vault-danger/30 rounded-xl p-3 text-xs text-vault-danger">
          {error}
        </div>
      )}

      {conflicts.length === 0 ? (
        <div className="text-center py-8 text-vault-muted text-sm">
          {t("No unresolved conflicts right now.")}
        </div>
      ) : (
        <div className="space-y-4">
          {conflicts.map((c) => {
            const isRevealed = revealed.has(c.item_id);
            const isResolving = resolving === c.item_id;
            const displayTitle = c.local?.title ?? c.incoming.title;

            return (
              <div
                key={c.item_id}
                className="bg-vault-surface border border-vault-border rounded-xl p-4 space-y-3"
              >
                <div className="flex items-center gap-2">
                  <IconAlertTriangle className="w-4 h-4 text-vault-warn shrink-0" />
                  <p className="text-sm font-medium text-vault-text truncate">
                    {displayTitle}
                  </p>
                </div>

                {!c.local && (
                  <p className="text-xs text-vault-danger">
                    {t(
                      'This entry no longer exists on this device. Only "Discard incoming" is available.',
                    )}
                  </p>
                )}

                <div className="grid grid-cols-[auto,1fr,1fr] gap-x-3 gap-y-2 text-xs">
                  <div />
                  <div className="text-vault-muted font-medium">
                    {t("This device")}
                  </div>
                  <div className="text-vault-muted font-medium">
                    {t("Incoming")}
                  </div>
                  {FIELD_LABELS.map(([key, label]) => {
                    const isPasswordField = key === "password";
                    const localVal = c.local
                      ? fieldValue(c.local, key, t("(empty)"))
                      : ", ";
                    const incomingVal = fieldValue(
                      c.incoming,
                      key,
                      t("(empty)"),
                    );
                    const changed = c.local ? localVal !== incomingVal : true;
                    return (
                      <Fragment key={key}>
                        <div className="text-vault-muted">{t(label)}</div>
                        <div
                          className={`truncate ${changed ? "text-vault-text" : "text-vault-muted"}`}
                        >
                          {isPasswordField && !isRevealed
                            ? "••••••••"
                            : localVal}
                        </div>
                        <div
                          className={`truncate ${changed ? "text-vault-accent" : "text-vault-muted"}`}
                        >
                          {isPasswordField && !isRevealed
                            ? "••••••••"
                            : incomingVal}
                        </div>
                      </Fragment>
                    );
                  })}
                </div>

                <button
                  onClick={() => toggleReveal(c.item_id)}
                  className="flex items-center gap-1.5 text-xs text-vault-muted hover:text-vault-accent transition-colors"
                >
                  {isRevealed ? (
                    <IconEyeOff className="w-3.5 h-3.5" />
                  ) : (
                    <IconEye className="w-3.5 h-3.5" />
                  )}
                  {isRevealed ? t("Hide password") : t("Show password")}
                </button>

                <div className="flex gap-3 pt-1">
                  {c.local && (
                    <button
                      onClick={() => resolve(c.item_id, false)}
                      disabled={isResolving}
                      className="flex-1 flex items-center justify-center gap-1.5 bg-vault-surface border border-vault-border
 rounded-xl py-2 text-xs text-vault-text disabled:opacity-50"
                    >
                      <IconX className="w-3.5 h-3.5" />{" "}
                      {t("Keep this device's version")}
                    </button>
                  )}
                  <button
                    onClick={() => resolve(c.item_id, true)}
                    disabled={isResolving}
                    className="flex-1 flex items-center justify-center gap-1.5 bg-vault-accent/10 border border-vault-accent/30
 hover:bg-vault-accent/20 rounded-xl py-2 text-xs text-vault-accent font-medium disabled:opacity-50"
                  >
                    <IconCheck className="w-3.5 h-3.5" />
                    {c.local ? t("Keep incoming version") : t("Discard incoming")}
                  </button>
                </div>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}
