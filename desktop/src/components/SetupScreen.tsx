// src/components/SetupScreen.tsx
import {
  IconArrowRight,
  IconCheckCircle,
  IconCopy,
  IconPlus,
  IconShield,
  IconX,
} from "../lib/icons";
import { useState } from "react";
import type { ChaosStep } from "../lib/tauri-bridge";
import * as api from "../lib/tauri-bridge";
import { LogoIcon } from "./LogoIcon";
import { useI18n } from "../lib/i18n";

const STEP_OPTIONS: { value: ChaosStep; label: string; color: string }[] = [
  { value: "unlock_low", label: "Unlock Low", color: "text-vault-low" },
  { value: "unlock_mid", label: "Unlock Mid", color: "text-vault-mid" },
  { value: "unlock_high", label: "Unlock High", color: "text-vault-high" },
  { value: "wipe_low", label: "Wipe Low", color: "text-vault-low" },
  { value: "wipe_mid", label: "Wipe Mid", color: "text-vault-mid" },
  { value: "wipe_high", label: "Wipe High", color: "text-vault-high" },
  {
    value: "swap_low_high",
    label: "Swap Low and High",
    color: "text-vault-accent",
  },
  {
    value: "swap_mid_high",
    label: "Swap Mid and High",
    color: "text-vault-accent",
  },
  {
    value: "swap_low_mid",
    label: "Swap Low and Mid",
    color: "text-vault-accent",
  },
];

interface Props {
  onDone: () => void;
}

export default function SetupScreen({ onDone }: Props) {
  const { t } = useI18n();
  const [step, setStep] = useState<1 | 2 | 3>(1);
  const [password, setPassword] = useState("");
  const [confirm, setConfirm] = useState("");
  const [sequence, setSequence] = useState<ChaosStep[]>([]);
  const [seedB, setSeedB] = useState("");
  const [copied, setCopied] = useState(false);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const pwMatch = password === confirm && password.length >= 8;

  const addStep = (s: ChaosStep) => {
    if (sequence.length < 6) setSequence((prev) => [...prev, s]);
  };

  const removeStep = (i: number) =>
    setSequence((prev) => prev.filter((_, idx) => idx !== i));

  const create = async () => {
    if (!pwMatch || sequence.length < 2) return;
    setLoading(true);
    setError(null);
    try {
      const result = await api.createVault(password, sequence);
      setSeedB(result.seed_b_hex);
      setStep(3);
    } catch (e: any) {
      setError(e.toString());
    } finally {
      setLoading(false);
    }
  };

  const copySeed = async () => {
    try {
      await api.copyText(seedB);
      setCopied(true);
      setTimeout(() => setCopied(false), 2000);
    } catch {}
  };

  return (
    <div className="min-h-screen bg-vault-bg flex flex-col items-center justify-center px-6 py-10">
      <div className="w-full max-w-md">
        {/* Header */}
        <div className="flex items-center gap-3 mb-8">
          <div className="w-10 h-10 rounded-xl bg-vault-accent/10 border border-vault-accent/30 flex items-center justify-center overflow-hidden">
            <LogoIcon className="w-6 h-6 object-contain" />
          </div>
          <div>
            <h1 className="text-base font-semibold text-vault-text">
              {t("Create Vault")}
            </h1>
            <p className="text-xs text-vault-muted">
              {t("Step {step} of 3", { step })}
            </p>
          </div>
        </div>

        {/* Step 1: Password */}
        {step === 1 && (
          <div className="space-y-4 fade-in">
            <h2 className="text-sm font-medium text-vault-muted uppercase tracking-widest">
              {t("Master Password")}
            </h2>
            <input
              type="password"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              placeholder={t("Choose a strong password (min 8 chars)")}
              className="w-full bg-vault-surface border border-vault-border rounded-xl px-4 py-3
 text-vault-text font-mono text-sm placeholder:text-vault-muted
 focus:border-vault-accent/60 focus:outline-none"
            />
            <input
              type="password"
              value={confirm}
              onChange={(e) => setConfirm(e.target.value)}
              placeholder={t("Confirm password")}
              className="w-full bg-vault-surface border border-vault-border rounded-xl px-4 py-3
 text-vault-text font-mono text-sm placeholder:text-vault-muted
 focus:border-vault-accent/60 focus:outline-none"
            />
            {confirm && !pwMatch && (
              <p className="text-vault-danger text-xs">
                {t("Passwords don't match or too short")}
              </p>
            )}
            <button
              onClick={() => setStep(2)}
              disabled={!pwMatch}
              className="w-full bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-40
 text-on-accent rounded-xl py-3 text-sm font-medium flex items-center justify-center gap-2"
            >
              {t("Next")} <IconArrowRight className="w-4 h-4 rtl:rotate-180" />
            </button>
          </div>
        )}

        {/* Step 2: Chaos sequence */}
        {step === 2 && (
          <div className="space-y-4 fade-in">
            <div>
              <h2 className="text-sm font-medium text-vault-muted uppercase tracking-widest">
                {t("Chaos Sequence")}
              </h2>
              <p className="text-xs text-vault-muted mt-1">
                {t(
                  "This exact sequence runs when your duress word is entered with your password: swaps physically exchange two tiers' contents, wipes truly destroy that tier only, then the vault opens normally. Minimum 2 steps. This cannot be changed later.",
                )}
              </p>
            </div>

            {/* Selected sequence */}
            <div className="min-h-12 bg-vault-surface border border-vault-border rounded-xl p-3 flex flex-wrap gap-2">
              {sequence.length === 0 && (
                <span className="text-vault-muted text-xs self-center">
                  {t("Add steps below...")}
                </span>
              )}
              {sequence.map((s, i) => {
                const opt = STEP_OPTIONS.find((o) => o.value === s)!;
                return (
                  <span
                    key={i}
                    className={`flex items-center gap-1 bg-vault-card border border-vault-border
 rounded-lg px-2 py-1 text-xs font-mono ${opt.color}`}
                  >
                    {i + 1}. {t(opt.label)}
                    <button
                      onClick={() => removeStep(i)}
                      className="ms-1 text-vault-muted hover:text-vault-danger"
                    >
                      <IconX className="w-3 h-3" />
                    </button>
                  </span>
                );
              })}
            </div>

            {/* Step picker */}
            <div className="grid grid-cols-2 gap-2">
              {STEP_OPTIONS.map((opt) => (
                <button
                  key={opt.value}
                  onClick={() => addStep(opt.value)}
                  className={`bg-vault-surface border border-vault-border hover:border-vault-accent/40
 rounded-xl px-3 py-2 text-xs font-mono text-start flex items-center gap-2 ${opt.color}`}
                >
                  <IconPlus className="w-3 h-3 shrink-0" />
                  {t(opt.label)}
                </button>
              ))}
            </div>

            {error && <p className="text-vault-danger text-xs">{error}</p>}

            <div className="flex gap-3">
              <button
                onClick={() => setStep(1)}
                className="flex-1 bg-vault-surface border border-vault-border hover:border-vault-accent/40
 text-vault-muted rounded-xl py-3 text-sm"
              >
                {t("Back")}
              </button>
              <button
                onClick={create}
                disabled={sequence.length < 2 || loading}
                className="flex-1 bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-40
 text-on-accent rounded-xl py-3 text-sm font-medium flex items-center justify-center gap-2"
              >
                {loading ? (
                  <span className="w-4 h-4 border-2 border-white/30 border-t-white rounded-full animate-spin" />
                ) : (
                  t("Create Vault")
                )}
              </button>
            </div>
          </div>
        )}

        {/* Step 3: IconSave Seed B */}
        {step === 3 && (
          <div className="space-y-4 fade-in">
            <h2 className="text-sm font-medium text-vault-muted uppercase tracking-widest">
              {t("Backup Seed B")}
            </h2>
            <p className="text-xs text-vault-muted leading-relaxed">
              {t(
                "This is your Seed B, an independent backup key. Store it offline on paper or a USB stick, in a different location. Without it you cannot restore encrypted backups. It will never be shown again.",
              )}
            </p>

            <div className="bg-vault-surface border border-vault-border rounded-xl p-4">
              <pre className="text-vault-ok font-mono text-xs break-all whitespace-pre-wrap leading-relaxed">
                {seedB}
              </pre>
            </div>

            <button
              onClick={copySeed}
              className="w-full bg-vault-surface border border-vault-border hover:border-vault-accent/40
 text-vault-text rounded-xl py-3 text-sm flex items-center justify-center gap-2"
            >
              {copied ? (
                <>
                  <IconCheckCircle className="w-4 h-4 text-vault-ok" />{" "}
                  {t("Copied")}
                </>
              ) : (
                <>
                  <IconCopy className="w-4 h-4" /> {t("Copy to clipboard")}
                </>
              )}
            </button>

            <button
              onClick={onDone}
              className="w-full bg-vault-accent hover:bg-vault-accent/90 text-on-accent
 rounded-xl py-3 text-sm font-medium flex items-center justify-center gap-2"
            >
              {t("Open Vault")}{" "}
              <IconArrowRight className="w-4 h-4 rtl:rotate-180" />
            </button>
          </div>
        )}
      </div>
    </div>
  );
}
