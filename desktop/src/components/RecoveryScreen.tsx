// src/components/RecoveryScreen.tsx
// Disaster-recovery flow: the user lost their master password (and possibly
// other auth-chain factors) but has emergency shares from a prior
// setup_emergency_access(). Submitting enough shares reconstructs the
// master key, decrypts the vault, and lets the user set a brand new
// password. Any extra auth-chain steps (pattern, security questions) are
// dropped in the process, the user re-adds them after recovering.
//
// This screen is reachable from the unlock screen WITHOUT needing to be
// logged in at all, which is the whole point.

import { useState, useEffect } from "react";
import {
  IconAlertTriangle,
  IconArrowLeft,
  IconEye,
  IconEyeOff,
  IconLifeBuoy,
  IconPlus,
  IconShieldCheck,
  IconTrash2,
} from "../lib/icons";
import * as api from "../lib/tauri-bridge";
import { useI18n } from "../lib/i18n";

interface Props {
  onBack: () => void;
  onRecovered: () => void;
}

export default function RecoveryScreen({ onBack, onRecovered }: Props) {
  const { t } = useI18n();
  const [status, setStatus] = useState<api.EmergencyStatus | null>(null);
  const [shares, setShares] = useState<string[]>([""]);
  const [newPassword, setNewPassword] = useState("");
  const [confirmPassword, setConfirmPassword] = useState("");
  const [show, setShow] = useState(false);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    api
      .emergencyAccessStatus()
      .then(setStatus)
      .catch(() =>
        setStatus({ configured: false, threshold: null, total: null }),
      );
  }, []);

  const updateShare = (i: number, v: string) => {
    setShares((prev) => prev.map((s, idx) => (idx === i ? v : s)));
  };
  const addShareField = () => setShares((prev) => [...prev, ""]);
  const removeShareField = (i: number) =>
    setShares((prev) => prev.filter((_, idx) => idx !== i));

  const passwordsMatch =
    newPassword.length > 0 && newPassword === confirmPassword;
  const enoughShares = status?.threshold
    ? shares.filter((s) => s.trim()).length >= status.threshold
    : false;

  const submit = async () => {
    setError(null);
    if (!enoughShares) {
      setError(
        t("You need at least {count} shares.", {
          count: status?.threshold ?? "?",
        }),
      );
      return;
    }
    if (!passwordsMatch) {
      setError(t("Passwords don't match."));
      return;
    }

    setLoading(true);
    try {
      const cleanShares = shares.map((s) => s.trim()).filter(Boolean);
      await api.recoverVaultWithShares(cleanShares, newPassword);
      onRecovered();
    } catch (e: any) {
      setError(String(e));
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="min-h-screen bg-vault-bg flex flex-col items-center justify-center px-6">
      <div className="w-full max-w-md">
        <button
          onClick={onBack}
          className="flex items-center gap-1.5 text-xs text-vault-muted hover:text-vault-text mb-6 transition-colors"
        >
          <IconArrowLeft className="w-3.5 h-3.5 rtl:rotate-180" />{" "}
          {t("Back to unlock")}
        </button>

        <div className="flex items-center gap-3 mb-6">
          <div className="w-11 h-11 rounded-2xl bg-vault-warn/10 border border-vault-warn/30 flex items-center justify-center shrink-0">
            <IconLifeBuoy className="w-5 h-5 text-vault-warn" />
          </div>
          <div>
            <h1 className="text-lg font-semibold text-vault-text">
              {t("Emergency Recovery")}
            </h1>
            <p className="text-xs text-vault-muted">
              {t("Restore access using your emergency shares")}
            </p>
          </div>
        </div>

        {status && !status.configured && (
          <div className="bg-vault-card border border-vault-border rounded-2xl p-5 text-center space-y-2">
            <IconAlertTriangle className="w-6 h-6 text-vault-muted mx-auto" />
            <p className="text-sm text-vault-text">
              {t("No emergency access configured")}
            </p>
            <p className="text-xs text-vault-muted">
              {t("This vault has no emergency recovery set up. Without the master password there is no way to recover it.")}
            </p>
          </div>
        )}

        {status?.configured && (
          <div className="bg-vault-surface border border-vault-border rounded-2xl p-6 space-y-5">
            <div className="flex items-center gap-2 text-xs text-vault-muted bg-vault-card border border-vault-border rounded-xl px-3 py-2">
              <IconShieldCheck className="w-3.5 h-3.5 text-vault-ok shrink-0" />
              {t("This vault requires")}{" "}
              <strong className="text-vault-text">
                {t("{threshold} of {total}", {
                  threshold: status.threshold ?? 0,
                  total: status.total ?? 0,
                })}
              </strong>{" "}
              {t("shares to recover.")}
            </div>

            {/* Share inputs */}
            <div className="space-y-2">
              <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest">
                {t("Emergency shares")}
              </p>
              {shares.map((s, i) => (
                <div key={i} className="flex items-center gap-2">
                  <input
                    value={s}
                    onChange={(e) => updateShare(i, e.target.value)}
                    placeholder={t("Share {number}", { number: i + 1 })}
                    className="flex-1 bg-vault-card border border-vault-border rounded-xl px-3 py-2.5
 text-vault-text font-mono text-xs placeholder:text-vault-muted
 focus:border-vault-accent/60 focus:outline-none transition-colors"
                  />
                  {shares.length > 1 && (
                    <button
                      onClick={() => removeShareField(i)}
                      aria-label={t("Remove share")}
                      className="text-vault-muted hover:text-vault-danger transition-colors shrink-0"
                    >
                      <IconTrash2 className="w-4 h-4" />
                    </button>
                  )}
                </div>
              ))}
              <button
                onClick={addShareField}
                className="flex items-center gap-1.5 text-xs text-vault-accent hover:underline"
              >
                <IconPlus className="w-3.5 h-3.5" /> {t("Add another share")}
              </button>
            </div>

            {/* New password */}
            <div className="space-y-2 pt-2 border-t border-vault-border">
              <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest">
                {t("Set a new master password")}
              </p>
              <div className="relative">
                <input
                  type={show ? "text" : "password"}
                  value={newPassword}
                  onChange={(e) => setNewPassword(e.target.value)}
                  placeholder={t("New master password")}
                  className="w-full bg-vault-card border border-vault-border rounded-xl px-4 py-3 pe-12
 text-vault-text font-mono text-sm placeholder:text-vault-muted
 focus:border-vault-accent/60 focus:outline-none transition-colors"
                />
                <button
                  type="button"
                  onClick={() => setShow((v) => !v)}
                  aria-label={show ? t("Hide") : t("Reveal")}
                  className="absolute end-3 top-1/2 -translate-y-1/2 text-vault-muted hover:text-vault-text transition-colors"
                >
                  {show ? (
                    <IconEyeOff className="w-4 h-4" />
                  ) : (
                    <IconEye className="w-4 h-4" />
                  )}
                </button>
              </div>
              <input
                type={show ? "text" : "password"}
                value={confirmPassword}
                onChange={(e) => setConfirmPassword(e.target.value)}
                placeholder={t("Confirm new password")}
                className="w-full bg-vault-card border border-vault-border rounded-xl px-4 py-3
 text-vault-text font-mono text-sm placeholder:text-vault-muted
 focus:border-vault-accent/60 focus:outline-none transition-colors"
              />
            </div>

            <div className="bg-vault-warn/5 border border-vault-warn/20 rounded-xl px-3 py-2.5">
              <p className="text-xs text-vault-warn leading-relaxed">
                {t("Recovering resets your auth chain to this new password only. Any pattern, extra password, or security question step is removed. You will need to set up emergency access again afterward.")}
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

            <button
              onClick={submit}
              disabled={loading || !enoughShares || !passwordsMatch}
              className="w-full bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-40
 text-on-accent rounded-xl py-3 text-sm font-medium transition-all"
            >
              {loading ? t("Recovering...") : t("Recover Vault")}
            </button>
          </div>
        )}
      </div>
    </div>
  );
}
