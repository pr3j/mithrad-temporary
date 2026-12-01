// src/components/EntryHistoryPanel.tsx
// Shows the 365-day edit history for a single vault entry.
// Sensitive field changes (passwords) are marked as [changed], the actual
// values are never shown here.

import { useState, useEffect } from "react";
import {
  IconAlertTriangle,
  IconCheckCircle,
  IconChevronDown,
  IconChevronRight,
  IconCopy,
  IconHistory,
  IconTrash2,
} from "../lib/icons";
import type { HistoryRecord, HistoryValue } from "../lib/tauri-bridge";
import * as api from "../lib/tauri-bridge";
import { formatDistanceToNow, format } from "date-fns";
import { faIR as faLocale, de as deLocale } from "date-fns/locale";
import { useI18n } from "../lib/i18n";

interface Props {
  entryId: string;
  entryTitle: string;
  /** Bumped by the parent after any save so the log reloads even though
   * entryId itself hasn't changed. */
  refreshKey?: number;
}

const FIELD_LABELS: Record<string, string> = {
  title: "Title",
  username: "Username",
  url: "URL",
  password: "Password",
  notes: "Notes",
  tags: "Tags",
  icon: "Icon",
  expiry: "Expiry",
  favorite: "Favorite",
  pinned: "Pinned",
  folder: "Folder",
  custom_fields: "Custom fields",
  totp: "2FA secret",
  attachment_added: "Attachment added",
  attachment_removed: "Attachment removed",
};

export default function EntryHistoryPanel({
  entryId,
  entryTitle,
  refreshKey,
}: Props) {
  const { lang, t } = useI18n();
  const [records, setRecords] = useState<HistoryRecord[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [expanded, setExpanded] = useState<Set<string>>(new Set());
  const [clearing, setClearing] = useState(false);
  const [confirmClear, setConfirmClear] = useState(false);
  const [copied, setCopied] = useState(false);

  const dateLocale =
    lang === "fa" ? faLocale : lang === "de" ? deLocale : undefined;

  const renderValue = (v: HistoryValue): React.ReactNode => {
    if (v.kind === "Redacted")
      return (
        <span className="italic text-vault-muted">
          {t("[changed, value hidden]")}
        </span>
      );
    if (v.kind === "None")
      return <span className="italic text-vault-muted">{t("Empty")}</span>;
    return (
      <span className="font-mono text-vault-text break-all">{v.data}</span>
    );
  };

  useEffect(() => {
    setLoading(true);
    api
      .listEntryHistory(entryId)
      .then(setRecords)
      .catch((e) => setError(String(e)))
      .finally(() => setLoading(false));
  }, [entryId, refreshKey]);

  const toggle = (id: string) =>
    setExpanded((prev) => {
      const n = new Set(prev);
      n.has(id) ? n.delete(id) : n.add(id);
      return n;
    });

  /** Plain-text rendering of one stored history value. Password changes are
   * stored redacted, so there is never a secret to copy out here. */
  const plainValue = (v: HistoryValue): string => {
    if (v.kind === "Redacted") return t("[changed, value hidden]");
    if (v.kind === "None") return `(${t("Empty")})`;
    return v.data;
  };

  /** Copies the whole edit history of this entity to the clipboard as text.
   * Read-only: nothing here modifies or clears the stored history. */
  const doCopy = async () => {
    const lines: string[] = [];
    lines.push(
      `${t("Edit history")}: ${entryTitle}`,
      `${t("Copied")}: ${format(new Date(), "PPpp", { locale: dateLocale })}`,
      "",
    );
    for (const rec of records) {
      const label = rec.field.startsWith("custom:")
        ? t("Custom field: {label}", {
            label: rec.field.slice("custom:".length),
          })
        : t(FIELD_LABELS[rec.field] ?? rec.field);
      const date = format(new Date(rec.timestamp * 1000), "PPpp", {
        locale: dateLocale,
      });
      lines.push(`${date} — ${label}`);
      lines.push(`  ${t("From")}: ${plainValue(rec.old_value)}`);
      lines.push(`  ${t("To")}: ${plainValue(rec.new_value)}`);
      lines.push("");
    }
    try {
      await api.copyText(lines.join("\n"));
      setCopied(true);
      setTimeout(() => setCopied(false), 2000);
    } catch (e: any) {
      setError(String(e));
    }
  };

  const doClear = async () => {
    setClearing(true);
    try {
      await api.clearEntryHistory(entryId);
      setRecords([]);
      setConfirmClear(false);
    } catch (e: any) {
      setError(String(e));
    }
    setClearing(false);
  };

  return (
    <div className="space-y-3">
      <div className="flex items-center justify-between">
        <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest flex items-center gap-2">
          <IconHistory className="w-3.5 h-3.5" />
          {t("Edit history")}
        </p>
        {records.length > 0 && !confirmClear && (
          <div className="flex items-center gap-3">
            <button
              onClick={doCopy}
              className="text-xs text-vault-muted hover:text-vault-accent transition-colors flex items-center gap-1"
              title={t("Copy history")}
            >
              {copied ? (
                <>
                  <IconCheckCircle className="w-3 h-3 text-vault-ok" />{" "}
                  {t("Copied")}
                </>
              ) : (
                <>
                  <IconCopy className="w-3 h-3" /> {t("Copy history")}
                </>
              )}
            </button>
            <button
              onClick={() => setConfirmClear(true)}
              className="text-xs text-vault-muted hover:text-vault-danger transition-colors flex items-center gap-1"
            >
              <IconTrash2 className="w-3 h-3" /> {t("Clear")}
            </button>
          </div>
        )}
        {confirmClear && (
          <div className="flex items-center gap-2">
            <span className="text-xs text-vault-danger">
              {t("Erase all history?")}
            </span>
            <button
              onClick={doClear}
              disabled={clearing}
              className="text-xs text-vault-danger underline"
            >
              {t("Yes")}
            </button>
            <button
              onClick={() => setConfirmClear(false)}
              className="text-xs text-vault-muted underline"
            >
              {t("Cancel")}
            </button>
          </div>
        )}
      </div>

      {loading && (
        <div className="flex items-center justify-center py-8">
          <span className="w-4 h-4 border-2 border-vault-muted border-t-vault-accent rounded-full animate-spin" />
        </div>
      )}

      {error && (
        <div
          className="flex items-center gap-2 text-xs text-vault-danger bg-vault-danger/5
 border border-vault-danger/20 rounded-xl px-3 py-2"
        >
          <IconAlertTriangle className="w-3.5 h-3.5 shrink-0" /> {error}
        </div>
      )}

      {!loading && !error && records.length === 0 && (
        <p className="text-xs text-vault-muted text-center py-6">
          {t("No edit history yet.")}
        </p>
      )}

      {!loading && records.length > 0 && (
        <div className="space-y-1.5">
          {records.map((rec) => {
            const open = expanded.has(rec.id);
            const label = rec.field.startsWith("custom:")
              ? t("Custom field: {label}", {
                  label: rec.field.slice("custom:".length),
                })
              : t(FIELD_LABELS[rec.field] ?? rec.field);
            const date = new Date(rec.timestamp * 1000);
            const ago = formatDistanceToNow(date, {
              addSuffix: true,
              locale: dateLocale,
            });
            const fullDate = format(date, "PPpp", { locale: dateLocale });
            return (
              <div
                key={rec.id}
                className="bg-vault-card border border-vault-border rounded-xl overflow-hidden"
              >
                <button
                  onClick={() => toggle(rec.id)}
                  className="w-full flex items-center gap-2 px-3 py-2.5 text-start hover:bg-vault-surface/50 transition-colors"
                >
                  {open ? (
                    <IconChevronDown className="w-3.5 h-3.5 text-vault-muted shrink-0" />
                  ) : (
                    <IconChevronRight className="w-3.5 h-3.5 text-vault-muted shrink-0 rtl:rotate-180" />
                  )}
                  <span className="flex-1 text-xs text-vault-text">
                    {t("{field} changed", { field: label })}
                  </span>
                  <span className="text-xs text-vault-muted" title={fullDate}>
                    {ago}
                  </span>
                </button>
                {open && (
                  <div className="border-t border-vault-border px-3 py-2.5 space-y-2 text-xs fade-in">
                    <div className="flex gap-2">
                      <span className="text-vault-muted w-10 shrink-0">
                        {t("From")}
                      </span>
                      {renderValue(rec.old_value)}
                    </div>
                    <div className="flex gap-2">
                      <span className="text-vault-muted w-10 shrink-0">
                        {t("To")}
                      </span>
                      {renderValue(rec.new_value)}
                    </div>
                    <p className="text-vault-muted">{fullDate}</p>
                  </div>
                )}
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}
