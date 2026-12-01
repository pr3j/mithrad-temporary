// src/components/BackupsPanel.tsx
// Scheduled automatic backups, independent of the master password (uses the
// vault's internal Seed B). Lets the user:
// - Toggle scheduled backups on/off, pick frequency and output folder
// - Run a backup right now
// - See existing backup files in the chosen folder
// - Restore the live vault from a chosen backup file (disaster recovery,
// requires the Seed B that was shown once at vault creation)

import { useState, useEffect, useCallback } from "react";
import { format } from "date-fns";
import type { Locale } from "date-fns";
import { faIR as faLocale, de as deLocale } from "date-fns/locale";
import {
  IconAlertTriangle,
  IconCheck,
  IconClock,
  IconFolderOpen,
  IconHardDrive,
  IconRotateCcw,
} from "../lib/icons";
import { IconPlay, IconFileArchive, IconCalendar } from "../lib/icons";
import { open } from "@tauri-apps/api/dialog";
import * as api from "../lib/tauri-bridge";
import type { BackupScheduleConfig, BackupFileInfo } from "../lib/tauri-bridge";
import { useI18n } from "../lib/i18n";
import NumberInput from "./NumberInput";

const FREQUENCY_OPTIONS = [
  { days: 1, label: "Daily" },
  { days: 7, label: "Weekly" },
  { days: 30, label: "Monthly" },
];

function formatBytes(b: number): string {
  if (b < 1024) return `${b} B`;
  if (b < 1024 * 1024) return `${(b / 1024).toFixed(1)} KB`;
  return `${(b / (1024 * 1024)).toFixed(1)} MB`;
}

function formatDate(
  ts: number,
  locale: Locale | undefined,
  neverLabel: string,
): string {
  if (!ts) return neverLabel;
  return format(new Date(ts * 1000), "yyyy-MM-dd HH:mm", { locale });
}

export default function BackupsPanel() {
  const { lang, t } = useI18n();
  const locale =
    lang === "fa" ? faLocale : lang === "de" ? deLocale : undefined;
  const [schedule, setSchedule] = useState<BackupScheduleConfig | null>(null);
  const [files, setFiles] = useState<BackupFileInfo[]>([]);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [success, setSuccess] = useState<string | null>(null);
  const [showRestore, setShowRestore] = useState(false);

  const load = useCallback(async () => {
    try {
      const cfg = await api.getBackupSchedule();
      setSchedule(cfg);
      if (cfg.outputDir) {
        setFiles(await api.listBackupFiles(cfg.outputDir));
      }
    } catch (e: any) {
      setError(String(e));
    }
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  const update = async (patch: Partial<BackupScheduleConfig>) => {
    if (!schedule) return;
    const next = { ...schedule, ...patch };
    setSchedule(next);
    try {
      await api.setBackupSchedule(next);
      if (next.outputDir) setFiles(await api.listBackupFiles(next.outputDir));
    } catch (e: any) {
      setError(String(e));
    }
  };

  const pickFolder = async () => {
    const selected = await open({
      title: t("Choose backup folder"),
      directory: true,
      multiple: false,
    });
    if (selected && typeof selected === "string") {
      await update({ outputDir: selected });
    }
  };

  const runNow = async () => {
    setBusy(true);
    setError(null);
    setSuccess(null);
    try {
      const path = await api.runBackupNow();
      setSuccess(
        t("Backup saved: {file}", { file: path.split(/[/\\]/).pop() ?? "" }),
      );
      await load();
      setTimeout(() => setSuccess(null), 4000);
    } catch (e: any) {
      setError(String(e));
    } finally {
      setBusy(false);
    }
  };

  if (!schedule) {
    return (
      <div className="flex justify-center py-8">
        <span className="w-5 h-5 border-2 border-vault-muted border-t-vault-accent rounded-full animate-spin" />
      </div>
    );
  }

  return (
    <div className="space-y-4 fade-in">
      <div className="bg-vault-card border border-vault-border rounded-xl px-4 py-3">
        <p className="text-xs text-vault-muted leading-relaxed">
          {t(
            "Backups wrap your entire vault file in an extra encryption layer keyed by Seed B (shown once when you created this vault), completely independent of your master password. Restoring requires Seed B, plus whatever password/auth-chain was active when the backup was taken.",
          )}
        </p>
      </div>

      {error && (
        <div
          className="flex items-center gap-2 text-xs text-vault-danger bg-vault-danger/5
 border border-vault-danger/20 rounded-xl px-3 py-2"
        >
          <IconAlertTriangle className="w-3.5 h-3.5 shrink-0" /> {error}
        </div>
      )}
      {success && (
        <div
          className="flex items-center gap-2 text-xs text-vault-ok bg-vault-ok/5
 border border-vault-ok/20 rounded-xl px-3 py-2 fade-in"
        >
          <IconCheck className="w-3.5 h-3.5 shrink-0" /> {success}
        </div>
      )}

      {/* Schedule toggle */}
      <div className="bg-vault-surface border border-vault-border rounded-xl overflow-hidden">
        <button
          onClick={() => update({ enabled: !schedule.enabled })}
          className="w-full flex items-center gap-3 px-4 py-3 hover:bg-vault-card/50 transition-colors text-start"
        >
          <div className="flex-1">
            <p className="text-sm text-vault-text">{t("Scheduled backups")}</p>
            <p className="text-xs text-vault-muted mt-0.5">
              {t("Automatically run when the vault is unlocked and due")}
            </p>
          </div>
          <div
            className={`w-10 h-5 rounded-full border-2 transition-colors relative shrink-0
 ${schedule.enabled ? "bg-vault-accent border-vault-accent" : "bg-vault-card border-vault-border"}`}
          >
            <div
              className={`w-3.5 h-3.5 rounded-full bg-white absolute top-0.5 transition-transform
 ${schedule.enabled ? "translate-x-4 rtl:-translate-x-4" : "translate-x-0.5 rtl:-translate-x-0.5"}`}
            />
          </div>
        </button>

        {schedule.enabled && (
          <div className="px-4 pb-4 space-y-3 border-t border-vault-border pt-3">
            <div>
              <p className="text-xs text-vault-muted mb-1.5">
                {t("Frequency")}
              </p>
              <div className="grid grid-cols-3 gap-2">
                {FREQUENCY_OPTIONS.map((opt) => (
                  <button
                    key={opt.days}
                    onClick={() => update({ frequencyDays: opt.days })}
                    className={`rounded-xl border py-2 text-xs transition-all font-medium
 ${
   schedule.frequencyDays === opt.days
     ? "border-vault-accent/60 bg-vault-accent/5 text-vault-accent"
     : "border-vault-border text-vault-muted hover:text-vault-text"
 }`}
                  >
                    {t(opt.label)}
                  </button>
                ))}
              </div>
            </div>

            <div>
              <p className="text-xs text-vault-muted mb-1.5">
                {t("Backup folder")}
              </p>
              <button
                onClick={pickFolder}
                className="w-full flex items-center gap-2 bg-vault-card border border-vault-border
 hover:border-vault-accent/40 rounded-xl px-3 py-2.5 text-start transition-colors"
              >
                <IconFolderOpen className="w-4 h-4 text-vault-muted shrink-0" />
                <span className="text-xs text-vault-text truncate flex-1">
                  {schedule.outputDir || t("Choose a folder...")}
                </span>
              </button>
            </div>

            <div>
              <p className="text-xs text-vault-muted mb-1.5">
                {t("Keep at most")}
              </p>
              <NumberInput
                min={1}
                max={100}
                value={schedule.maxBackups}
                ariaLabel={t("Keep at most")}
                onCommit={(n) => update({ maxBackups: n })}
                className="w-24 bg-vault-card border border-vault-border rounded-xl px-3 py-2
 text-vault-text text-sm focus:border-vault-accent/60 focus:outline-none"
              />
              <span className="text-xs text-vault-muted ms-2">
                {t("backups (oldest pruned first)")}
              </span>
            </div>

            <div className="flex items-center gap-1.5 text-xs text-vault-muted">
              <IconClock className="w-3.5 h-3.5" />
              {t("Last backup: {date}", {
                date: formatDate(schedule.lastBackupAt, locale, t("Never")),
              })}
            </div>
          </div>
        )}
      </div>

      <button
        onClick={runNow}
        disabled={busy || !schedule.outputDir}
        className="w-full flex items-center justify-center gap-2 bg-vault-accent hover:bg-vault-accent/90
 disabled:opacity-40 text-on-accent rounded-xl py-2.5 text-sm font-medium transition-all"
      >
        <IconPlay className="w-4 h-4" />
        {busy ? t("Backing up...") : t("Run Backup Now")}
      </button>
      {!schedule.outputDir && (
        <p className="text-xs text-vault-muted text-center -mt-2">
          {t("Choose a backup folder first")}
        </p>
      )}

      {/* Existing backups */}
      {files.length > 0 && (
        <div className="bg-vault-surface border border-vault-border rounded-xl overflow-hidden">
          <div className="px-4 py-2.5 border-b border-vault-border flex items-center gap-2">
            <IconFileArchive className="w-3.5 h-3.5 text-vault-muted" />
            <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest">
              {t("Backups ({count})", { count: files.length })}
            </p>
          </div>
          <div className="divide-y divide-vault-border max-h-56 overflow-y-auto">
            {files
              .slice()
              .reverse()
              .map((f) => (
                <div
                  key={f.path}
                  className="flex items-center gap-3 px-4 py-2.5"
                >
                  <IconCalendar className="w-3.5 h-3.5 text-vault-muted shrink-0" />
                  <div className="flex-1 min-w-0">
                    <p className="text-xs text-vault-text truncate">
                      {f.filename}
                    </p>
                    <p className="text-xs text-vault-muted">
                      {formatDate(f.created_at, locale, t("Never"))} ·{" "}
                      {formatBytes(f.size_bytes)}
                    </p>
                  </div>
                </div>
              ))}
          </div>
        </div>
      )}

      {/* Restore */}
      <div className="pt-2 border-t border-vault-border">
        {!showRestore ? (
          <button
            onClick={() => setShowRestore(true)}
            className="w-full flex items-center justify-center gap-1.5 text-xs text-vault-muted
 hover:text-vault-text transition-colors"
          >
            <IconRotateCcw className="w-3.5 h-3.5" />{" "}
            {t("Restore from a backup file")}
          </button>
        ) : (
          <RestorePanel onCancel={() => setShowRestore(false)} />
        )}
      </div>
    </div>
  );
}

function RestorePanel({ onCancel }: { onCancel: () => void }) {
  const { t } = useI18n();
  const [path, setPath] = useState<string | null>(null);
  const [seedB, setSeedB] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [done, setDone] = useState(false);

  const pickFile = async () => {
    const selected = await open({
      title: t("Choose backup file"),
      multiple: false,
      directory: false,
    });
    if (selected && typeof selected === "string") setPath(selected);
  };

  const restore = async () => {
    if (!path || !seedB.trim()) return;
    setBusy(true);
    setError(null);
    try {
      await api.restoreFromBackupFile(path, seedB.trim());
      setDone(true);
    } catch (e: any) {
      setError(String(e));
    } finally {
      setBusy(false);
    }
  };

  if (done) {
    return (
      <div className="bg-vault-ok/5 border border-vault-ok/20 rounded-xl p-4 text-center space-y-2 fade-in">
        <IconCheck className="w-5 h-5 text-vault-ok mx-auto" />
        <p className="text-sm text-vault-text">{t("Vault restored")}</p>
        <p className="text-xs text-vault-muted">
          {t(
            "Lock and unlock the app to use the restored vault, it now requires the password/auth-chain from when this backup was taken.",
          )}
        </p>
      </div>
    );
  }

  return (
    <div className="bg-vault-warn/5 border border-vault-warn/30 rounded-xl p-4 space-y-3 fade-in">
      <div className="flex items-center gap-2">
        <IconAlertTriangle className="w-4 h-4 text-vault-warn shrink-0" />
        <p className="text-xs text-vault-warn font-medium">
          {t("This overwrites your live vault file with the chosen backup")}
        </p>
      </div>

      <button
        onClick={pickFile}
        className="w-full flex items-center gap-2 bg-vault-card border border-vault-border
 hover:border-vault-accent/40 rounded-xl px-3 py-2.5 text-start transition-colors"
      >
        <IconFileArchive className="w-4 h-4 text-vault-muted shrink-0" />
        <span className="text-xs text-vault-text truncate flex-1">
          {path ?? t("Choose backup file...")}
        </span>
      </button>

      <input
        value={seedB}
        onChange={(e) => setSeedB(e.target.value)}
        placeholder={t("Seed B (shown once at vault creation)")}
        className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2.5
 text-vault-text font-mono text-xs placeholder:text-vault-muted
 focus:border-vault-accent/60 focus:outline-none transition-colors"
      />

      {error && <p className="text-xs text-vault-danger">{error}</p>}

      <div className="flex gap-2">
        <button
          onClick={onCancel}
          className="flex-1 bg-vault-card border border-vault-border text-vault-muted
 hover:text-vault-text rounded-xl py-2 text-sm transition-colors"
        >
          {t("Cancel")}
        </button>
        <button
          onClick={restore}
          disabled={busy || !path || !seedB.trim()}
          className="flex-1 bg-vault-warn/20 border border-vault-warn/40 hover:bg-vault-warn/30
 text-vault-warn font-medium rounded-xl py-2 text-sm transition-colors disabled:opacity-40"
        >
          {busy ? t("Restoring...") : t("Restore")}
        </button>
      </div>
    </div>
  );
}
