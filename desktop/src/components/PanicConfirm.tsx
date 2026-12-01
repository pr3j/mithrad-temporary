// src/components/PanicConfirm.tsx
import { useState } from "react";
import { IconAlertTriangle } from "../lib/icons";
import * as api from "../lib/tauri-bridge";
import { useI18n } from "../lib/i18n";

interface Props {
  onCancel: () => void;
  onDone: () => void;
}

export default function PanicConfirm({ onCancel, onDone }: Props) {
  const { t } = useI18n();
  const [confirm, setConfirm] = useState("");
  const [loading, setLoading] = useState(false);

  const fire = async () => {
    if (confirm !== "WIPE") return;
    setLoading(true);
    await api.globalPanic();
    onDone();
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
              {t("Global Panic Wipe")}
            </h2>
            <p className="text-xs text-vault-muted">
              {t("All tiers will be destroyed")}
            </p>
          </div>
        </div>

        <p className="text-xs text-vault-muted leading-relaxed">
          {t("This overwrites every entry in every tier three times, then deletes the vault file.")}
          <strong className="text-vault-text"> {t("This cannot be undone.")}</strong>
        </p>

        <div>
          <p className="text-xs text-vault-muted mb-2">
            {t("Type this to confirm:")}{" "}
            <span className="font-mono text-vault-danger">WIPE</span>
          </p>
          <input
            value={confirm}
            onChange={(e) => setConfirm(e.target.value)}
            placeholder="WIPE"
            className="w-full bg-vault-card border border-vault-border rounded-xl px-4 py-3
 text-vault-danger font-mono text-sm placeholder:text-vault-muted
 focus:border-vault-danger/60 focus:outline-none"
          />
        </div>

        <div className="flex gap-3">
          <button
            onClick={onCancel}
            className="flex-1 bg-vault-card border border-vault-border rounded-xl py-3 text-sm text-vault-muted"
          >
            {t("Cancel")}
          </button>
          <button
            onClick={fire}
            disabled={confirm !== "WIPE" || loading}
            className="flex-1 bg-vault-danger/20 border border-vault-danger/40 hover:bg-vault-danger/30
 disabled:opacity-40 rounded-xl py-3 text-sm text-vault-danger font-medium"
          >
            {loading ? t("Wiping...") : t("Wipe Everything")}
          </button>
        </div>
      </div>
    </div>
  );
}
