// src/components/FactoryResetConfirm.tsx
// Confirmation modal for File -> Factory Reset.... The backend command works
// while locked (that's the whole point, it's the recovery path for a
// login screen that can never succeed), so this modal is the only guard:
// the user must type the phrase to prove the click wasn't accidental.
interface Props {
  onCancel: () => void;
  onDone: () => void;
}

import { useState } from "react";
import { IconAlertTriangle } from "../lib/icons";
import * as api from "../lib/tauri-bridge";
import { useI18n } from "../lib/i18n";

const CONFIRM_PHRASE = "RESET";

export default function FactoryResetConfirm({ onCancel, onDone }: Props) {
  const { t } = useI18n();
  const [confirm, setConfirm] = useState("");
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const fire = async () => {
    if (confirm !== CONFIRM_PHRASE) return;
    setLoading(true);
    setError(null);
    try {
      await api.factoryReset();
      onDone();
    } catch (e: any) {
      setError(String(e));
      setLoading(false);
    }
  };

  return (
    <div className="fixed inset-0 bg-black/80 flex items-center justify-center z-50 px-6">
      <div className="w-full max-w-sm bg-vault-surface border border-vault-danger/40 rounded-2xl p-6 space-y-5 fade-in">
        <div className="flex items-center gap-3">
          <div className="w-10 h-10 rounded-xl bg-vault-danger/10 border border-vault-danger/30 flex items-center justify-center">
            <IconAlertTriangle className="w-5 h-5 text-vault-danger" />
          </div>
          <div>
            <h2 className="text-sm font-semibold text-vault-danger">
              {t("Factory Reset")}
            </h2>
            <p className="text-xs text-vault-muted">
              {t("Deletes the vault and all its traces")}
            </p>
          </div>
        </div>

        <p className="text-xs text-vault-muted leading-relaxed">
          {t("This permanently deletes the current vault file, its duress shadow, and every sync mirror, then takes Mithrad back to the first-launch create-vault screen. Your window and theme preferences are kept.")}
          <strong className="text-vault-text"> {t("This cannot be undone.")}</strong>
        </p>

        <div>
          <p className="text-xs text-vault-muted mb-2">
            {t("Type this to confirm:")}{" "}
            <span className="font-mono text-vault-danger">
              {CONFIRM_PHRASE}
            </span>
          </p>
          <input
            value={confirm}
            onChange={(e) => setConfirm(e.target.value)}
            onKeyDown={(e) => e.key === "Enter" && fire()}
            placeholder={CONFIRM_PHRASE}
            className="w-full bg-vault-card border border-vault-border rounded-xl px-4 py-3
 text-vault-danger font-mono text-sm placeholder:text-vault-muted
 focus:border-vault-danger/60 focus:outline-none"
          />
        </div>

        {error && <p className="text-xs text-vault-danger">{error}</p>}

        <div className="flex gap-3">
          <button
            onClick={onCancel}
            className="flex-1 bg-vault-card border border-vault-border rounded-xl py-3 text-sm text-vault-muted"
          >
            {t("Cancel")}
          </button>
          <button
            onClick={fire}
            disabled={confirm !== CONFIRM_PHRASE || loading}
            className="flex-1 bg-vault-danger/20 border border-vault-danger/40 hover:bg-vault-danger/30
 disabled:opacity-40 rounded-xl py-3 text-sm text-vault-danger font-medium"
          >
            {loading ? t("Resetting...") : t("Delete Everything")}
          </button>
        </div>
      </div>
    </div>
  );
}
