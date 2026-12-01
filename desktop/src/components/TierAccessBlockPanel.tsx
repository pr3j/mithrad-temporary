// src/components/TierAccessBlockPanel.tsx
// Rendered inside VaultView in place of the entry list when the active
// tier is currently inaccessible due to a parental-control restriction
// (time window or PIN gate) or travel mode. The vault stays unlocked,
// only this one tier's contents are withheld.

import { useState } from "react";
import { IconClock, IconDelete, IconLock, IconPlane } from "../lib/icons";
import type { TierAccessBlock } from "../hooks/useVault";
import { formatMinuteOfDay } from "../lib/tauri-bridge";
import { useI18n } from "../lib/i18n";

interface Props {
  block: TierAccessBlock;
  onSubmitPin: (pin: string) => Promise<boolean>;
}

export default function TierAccessBlockPanel({ block, onSubmitPin }: Props) {
  const { t } = useI18n();

  if (block.kind === "travel") {
    return (
      <BlockShell
        icon={<IconPlane className="w-6 h-6 text-vault-accent" />}
        title={t("Hidden while traveling")}
        message={t("This tier is hidden because travel mode is active. Turn off travel mode in Settings to see it again.")}
      />
    );
  }

  if (block.kind === "time_window") {
    return (
      <BlockShell
        icon={<IconClock className="w-6 h-6 text-vault-warn" />}
        title={t("Outside allowed hours")}
        message={t("This tier is only accessible between {start} and {end}.", {
          start: formatMinuteOfDay(block.start_minute),
          end: formatMinuteOfDay(block.end_minute),
        })}
      />
    );
  }

  return <PinPrompt onSubmitPin={onSubmitPin} />;
}

function BlockShell({
  icon,
  title,
  message,
}: {
  icon: React.ReactNode;
  title: string;
  message: string;
}) {
  return (
    <div className="flex flex-col items-center justify-center h-64 text-center px-8 gap-3 fade-in">
      <div className="w-12 h-12 rounded-2xl bg-vault-card border border-vault-border flex items-center justify-center">
        {icon}
      </div>
      <p className="text-sm font-medium text-vault-text">{title}</p>
      <p className="text-xs text-vault-muted max-w-xs">{message}</p>
    </div>
  );
}

function PinPrompt({
  onSubmitPin,
}: {
  onSubmitPin: (pin: string) => Promise<boolean>;
}) {
  const { t } = useI18n();
  const [pin, setPin] = useState("");
  const [error, setError] = useState(false);
  const [checking, setChecking] = useState(false);

  const submit = async () => {
    if (pin.length < 4) return;
    setChecking(true);
    setError(false);
    const ok = await onSubmitPin(pin);
    setChecking(false);
    if (!ok) {
      setError(true);
      setPin("");
    }
  };

  const press = (digit: string) => {
    if (pin.length >= 12) return;
    setError(false);
    setPin((p) => p + digit);
  };

  return (
    <div className="flex flex-col items-center justify-center h-64 gap-4 fade-in">
      <div className="w-12 h-12 rounded-2xl bg-vault-card border border-vault-border flex items-center justify-center">
        <IconLock className="w-6 h-6 text-vault-accent" />
      </div>
      <p className="text-sm font-medium text-vault-text">
        {t("Enter PIN to view this tier")}
      </p>

      {/* Dot indicator */}
      <div className={`flex gap-2 ${error ? "shake" : ""}`}>
        {Array.from({ length: Math.max(pin.length, 4) }).map((_, i) => (
          <span
            key={i}
            className={`w-2.5 h-2.5 rounded-full border ${
              i < pin.length
                ? "bg-vault-accent border-vault-accent"
                : "border-vault-border"
            }`}
          />
        ))}
      </div>
      {error && <p className="text-xs text-vault-danger">{t("Incorrect PIN")}</p>}

      {/* Keypad */}
      <div className="grid grid-cols-3 gap-2 w-48">
        {["1", "2", "3", "4", "5", "6", "7", "8", "9"].map((d) => (
          <button
            key={d}
            onClick={() => press(d)}
            disabled={checking}
            className="aspect-square rounded-xl bg-vault-card border border-vault-border text-vault-text
 text-lg font-medium hover:border-vault-accent/40 transition-colors disabled:opacity-40"
          >
            {d}
          </button>
        ))}
        <button
          onClick={() => setPin("")}
          disabled={checking}
          className="aspect-square rounded-xl bg-vault-card border border-vault-border text-vault-muted
 text-xs hover:text-vault-text transition-colors disabled:opacity-40"
        >
          {t("Clear")}
        </button>
        <button
          onClick={() => press("0")}
          disabled={checking}
          className="aspect-square rounded-xl bg-vault-card border border-vault-border text-vault-text
 text-lg font-medium hover:border-vault-accent/40 transition-colors disabled:opacity-40"
        >
          0
        </button>
        <button
          onClick={() => setPin((p) => p.slice(0, -1))}
          disabled={checking}
          aria-label={t("Delete last digit")}
          className="aspect-square rounded-xl bg-vault-card border border-vault-border text-vault-muted
 flex items-center justify-center hover:text-vault-text transition-colors disabled:opacity-40"
        >
          <IconDelete className="w-4 h-4" />
        </button>
      </div>

      <button
        onClick={submit}
        disabled={pin.length < 4 || checking}
        className="bg-vault-accent/10 border border-vault-accent/30 text-vault-accent rounded-xl
 px-6 py-2 text-sm font-medium hover:bg-vault-accent/20 transition-colors disabled:opacity-40"
      >
        {checking ? t("Checking...") : t("Unlock Tier")}
      </button>
    </div>
  );
}
