// src/components/EmergencyAccessPanel.tsx
// Set up (or clear) Shamir-based emergency access. Shares are shown ONCE,
// the user must copy/save them immediately (to trusted people, a safe,
// a password manager NOT this one, etc). Mithrad never stores the shares.

import { useState, useEffect } from "react";
import {
  IconAlertTriangle,
  IconCheck,
  IconCopy,
  IconDownload,
  IconLifeBuoy,
  IconShieldCheck,
  IconTrash2,
  IconUsers,
} from "../lib/icons";
import * as api from "../lib/tauri-bridge";
import { useI18n } from "../lib/i18n";
import NumberInput from "./NumberInput";

export default function EmergencyAccessPanel() {
  const { t } = useI18n();
  const [status, setStatus] = useState<api.EmergencyStatus | null>(null);
  const [threshold, setThreshold] = useState(2);
  const [total, setTotal] = useState(3);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [result, setResult] = useState<api.EmergencySetupResult | null>(null);
  const [copiedIdx, setCopiedIdx] = useState<number | null>(null);
  const [confirmClear, setConfirmClear] = useState(false);

  const load = () => {
    api
      .emergencyAccessStatus()
      .then(setStatus)
      .catch(() => {});
  };
  useEffect(load, []);

  const setup = async () => {
    setError(null);
    if (threshold < 2 || total < threshold) {
      setError(
        t("The threshold must be at least 2 and no more than the total shares."),
      );
      return;
    }
    setBusy(true);
    try {
      const r = await api.setupEmergencyAccess(threshold, total);
      setResult(r);
      load();
    } catch (e: any) {
      setError(String(e));
    } finally {
      setBusy(false);
    }
  };

  const clear = async () => {
    setBusy(true);
    try {
      await api.clearEmergencyAccess();
      setResult(null);
      setConfirmClear(false);
      load();
    } catch (e: any) {
      setError(String(e));
    } finally {
      setBusy(false);
    }
  };

  const copyShare = async (i: number, text: string) => {
    try {
      await api.copyText(text);
      setCopiedIdx(i);
      setTimeout(() => setCopiedIdx(null), 1500);
    } catch {}
  };

  const downloadAll = () => {
    if (!result) return;
    const text = result.shares
      .map((s, i) =>
        t("Share {n} of {total}: {share}", {
          n: i + 1,
          total: result.total,
          share: s,
        }),
      )
      .join("\n\n");
    const blob = new Blob([text], { type: "text/plain" });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = "mithrad-emergency-shares.txt";
    document.body.appendChild(a);
    a.click();
    document.body.removeChild(a);
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  };

  return (
    <div className="space-y-4 fade-in">
      <div className="bg-vault-card border border-vault-border rounded-xl px-4 py-3">
        <p className="text-xs text-vault-muted leading-relaxed">
          {t(
            "Emergency access splits a recovery key into several shares using Shamir's Secret Sharing. Give shares to trusted people or store them in separate safe places.",
          )}{" "}
          {t(
            "Recovery needs the threshold number of shares together. Fewer than that reveal nothing, even combined.",
          )}
        </p>
      </div>

      {status?.configured && !result && (
        <div className="bg-vault-ok/5 border border-vault-ok/20 rounded-xl px-4 py-3 flex items-center gap-3">
          <IconShieldCheck className="w-5 h-5 text-vault-ok shrink-0" />
          <div className="flex-1">
            <p className="text-sm text-vault-text">
              {t("Emergency access is active")}
            </p>
            <p className="text-xs text-vault-muted">
              {t("{threshold} of {total} shares required to recover", {
                threshold: status.threshold ?? "",
                total: status.total ?? "",
              })}
            </p>
          </div>
        </div>
      )}

      {/* Result: shares to copy/save, shown ONCE */}
      {result && (
        <div className="bg-vault-warn/5 border border-vault-warn/30 rounded-xl p-4 space-y-3 fade-in">
          <div className="flex items-center gap-2">
            <IconAlertTriangle className="w-4 h-4 text-vault-warn shrink-0" />
            <p className="text-sm text-vault-warn font-medium">
              {t("Save these shares now, they will not be shown again")}
            </p>
          </div>
          <div className="space-y-2">
            {result.shares.map((s, i) => (
              <div
                key={i}
                className="flex items-center gap-2 bg-vault-card border border-vault-border rounded-lg px-3 py-2"
              >
                <span className="text-xs text-vault-muted w-14 shrink-0">
                  {t("Share {n}", { n: i + 1 })}
                </span>
                <span className="flex-1 font-mono text-xs text-vault-text truncate">
                  {s}
                </span>
                <button
                  onClick={() => copyShare(i, s)}
                  className="text-vault-muted hover:text-vault-text transition-colors shrink-0"
                >
                  {copiedIdx === i ? (
                    <IconCheck className="w-3.5 h-3.5 text-vault-ok" />
                  ) : (
                    <IconCopy className="w-3.5 h-3.5" />
                  )}
                </button>
              </div>
            ))}
          </div>
          <button
            onClick={downloadAll}
            className="w-full flex items-center justify-center gap-1.5 text-xs text-vault-accent
 border border-vault-accent/30 hover:bg-vault-accent/5 rounded-lg px-3 py-2 transition-colors"
          >
            <IconDownload className="w-3.5 h-3.5" />{" "}
            {t("Download all shares as .txt")}
          </button>
          <p className="text-xs text-vault-muted">
            {t(
              "Hand these {total} shares to different trusted people or keep them in different places. Any {threshold} of them together can recover this vault.",
              { total: result.total ?? "", threshold: result.threshold ?? "" },
            )}
          </p>
          <button
            onClick={() => setResult(null)}
            className="w-full text-xs text-vault-muted hover:text-vault-text underline"
          >
            {t("Done, I have saved them")}
          </button>
        </div>
      )}

      {/* Setup form */}
      {!result && (
        <div className="bg-vault-surface border border-vault-border rounded-xl p-4 space-y-4">
          <p className="text-sm font-medium text-vault-text flex items-center gap-2">
            <IconUsers className="w-4 h-4 text-vault-muted" />
            {status?.configured
              ? t("Replace emergency access")
              : t("Set up emergency access")}
          </p>

          <div className="grid grid-cols-2 gap-3">
            <div>
              <label className="text-xs text-vault-muted">
                {t("Total shares")}
              </label>
              <NumberInput
                min={2}
                max={10}
                value={total}
                ariaLabel={t("Total shares")}
                onCommit={(n) => {
                  setTotal(n);
                  setThreshold((prev) => Math.min(prev, n));
                }}
                className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2 mt-1
 text-vault-text text-sm focus:border-vault-accent/60 focus:outline-none"
              />
            </div>
            <div>
              <label className="text-xs text-vault-muted">
                {t("Required to recover")}
              </label>
              <NumberInput
                min={2}
                max={total}
                value={threshold}
                ariaLabel={t("Required to recover")}
                onCommit={setThreshold}
                className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2 mt-1
 text-vault-text text-sm focus:border-vault-accent/60 focus:outline-none"
              />
            </div>
          </div>

          {error && <p className="text-xs text-vault-danger">{error}</p>}

          <button
            onClick={setup}
            disabled={busy}
            className="w-full bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-40
 text-on-accent rounded-xl py-2.5 text-sm font-medium transition-all
 flex items-center justify-center gap-2"
          >
            <IconLifeBuoy className="w-4 h-4" />
            {busy
              ? t("Generating...")
              : status?.configured
                ? t("Replace Shares")
                : t("Generate Shares")}
          </button>

          {status?.configured && (
            <>
              {!confirmClear ? (
                <button
                  onClick={() => setConfirmClear(true)}
                  className="w-full flex items-center justify-center gap-1.5 text-xs text-vault-danger
 hover:bg-vault-danger/5 rounded-lg px-3 py-2 transition-colors"
                >
                  <IconTrash2 className="w-3.5 h-3.5" />{" "}
                  {t("Disable emergency access")}
                </button>
              ) : (
                <div className="flex items-center justify-center gap-3 text-xs">
                  <span className="text-vault-danger">
                    {t("Disable emergency access?")}
                  </span>
                  <button
                    onClick={clear}
                    disabled={busy}
                    className="text-vault-danger underline"
                  >
                    {t("Yes, disable")}
                  </button>
                  <button
                    onClick={() => setConfirmClear(false)}
                    className="text-vault-muted underline"
                  >
                    {t("Cancel")}
                  </button>
                </div>
              )}
            </>
          )}
        </div>
      )}
    </div>
  );
}
