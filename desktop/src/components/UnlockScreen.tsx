// src/components/UnlockScreen.tsx
import {
  IconEye,
  IconEyeOff,
  IconHelpCircle,
  IconKeyRound,
  IconLifeBuoy,
  IconLock,
  IconShield,
} from "../lib/icons";
import { useEffect, useRef, useState } from "react";
import { LogoIcon } from "./LogoIcon";
import PatternInput from "./PatternInput";
import { useI18n } from "../lib/i18n";
import type { StepInfo } from "../lib/tauri-bridge";

interface Props {
  onUnlock: (password: string) => void;
  onSubmitStep: (answer: string) => void;
  pendingAuthStep: StepInfo | null;
  loading: boolean;
  error: string | null;
  onOpenRecovery: () => void;
}

export default function UnlockScreen({
  onUnlock,
  onSubmitStep,
  pendingAuthStep,
  loading,
  error,
  onOpenRecovery,
}: Props) {
  const [password, setPassword] = useState("");
  const [stepAnswer, setStepAnswer] = useState("");
  const [show, setShow] = useState(false);
  const [shake, setShake] = useState(false);
  const inputRef = useRef<HTMLInputElement>(null);
  const { t } = useI18n();

  const onStep = pendingAuthStep !== null;

  useEffect(() => {
    inputRef.current?.focus();
  }, [onStep]);

  useEffect(() => {
    if (error) {
      setShake(true);
      setTimeout(() => setShake(false), 400);
    }
  }, [error]);

  const submit = () => {
    if (onStep) {
      if (pendingAuthStep!.kind === "pattern") return; // handled by PatternInput onChange
      if (stepAnswer.trim()) {
        onSubmitStep(stepAnswer);
        setStepAnswer("");
      }
    } else if (password.trim()) {
      onUnlock(password);
    }
  };

  const submitPattern = (pattern: string) => {
    onSubmitStep(pattern);
  };

  return (
    <div className="min-h-screen bg-vault-bg flex flex-col items-center justify-center px-6">
      {/* Logo with actual image */}
      <div className="mb-10 flex flex-col items-center gap-3">
        <div className="w-14 h-14 rounded-2xl bg-vault-accent/10 border border-vault-accent/30 flex items-center justify-center overflow-hidden">
          <LogoIcon className="w-8 h-8 object-contain" />
        </div>
        <div className="text-center">
          <h1 className="text-xl font-semibold text-vault-text tracking-tight">
            Mithrad
          </h1>
          <p className="text-xs text-vault-muted mt-0.5">
            {t("Offline. Encrypted. Coercion resistant.")}
          </p>
        </div>
      </div>

      {/* Form */}
      <div className={`w-full max-w-sm ${shake ? "shake" : ""}`}>
        <div className="bg-vault-surface border border-vault-border rounded-2xl p-6 space-y-4">
          {!onStep && (
            <>
              <div className="relative">
                <input
                  ref={inputRef}
                  type={show ? "text" : "password"}
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  onKeyDown={(e) => e.key === "Enter" && submit()}
                  placeholder={t("Master password")}
                  className="w-full bg-vault-card border border-vault-border rounded-xl px-4 py-3 pe-12
 text-vault-text font-mono text-sm placeholder:text-vault-muted
 focus:border-vault-accent/60 focus:outline-none transition-colors"
                  disabled={loading}
                />
                <button
                  type="button"
                  onClick={() => setShow((v) => !v)}
                  className="absolute end-3 top-1/2 -translate-y-1/2 text-vault-muted hover:text-vault-text transition-colors"
                >
                  {show ? (
                    <IconEyeOff className="w-4 h-4" />
                  ) : (
                    <IconEye className="w-4 h-4" />
                  )}
                </button>
              </div>

              {error && (
                <p className="text-vault-danger text-xs px-1 fade-in leading-relaxed">
                  {error}
                </p>
              )}

              <button
                onClick={submit}
                disabled={loading || !password.trim()}
                className="w-full bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-40
 text-on-accent rounded-xl py-3 text-sm font-medium transition-all
 flex items-center justify-center gap-2"
              >
                {loading ? (
                  <span className="w-4 h-4 border-2 border-white/30 border-t-white rounded-full animate-spin" />
                ) : (
                  <IconLock className="w-4 h-4" />
                )}
                {loading ? t("Unlocking...") : t("Unlock")}
              </button>
            </>
          )}

          {onStep && pendingAuthStep && (
            <div className="fade-in space-y-4">
              <div className="flex items-center gap-2 text-xs text-vault-muted">
                <StepIcon kind={pendingAuthStep.kind} />
                <span>{t("Additional verification required")}</span>
              </div>

              {pendingAuthStep.kind === "password" && (
                <>
                  <input
                    ref={inputRef}
                    type={show ? "text" : "password"}
                    value={stepAnswer}
                    onChange={(e) => setStepAnswer(e.target.value)}
                    onKeyDown={(e) => e.key === "Enter" && submit()}
                    placeholder={t("Additional password")}
                    className="w-full bg-vault-card border border-vault-border rounded-xl px-4 py-3
 text-vault-text font-mono text-sm placeholder:text-vault-muted
 focus:border-vault-accent/60 focus:outline-none transition-colors"
                    disabled={loading}
                  />
                  {error && (
                    <p className="text-vault-danger text-xs px-1 fade-in">
                      {error}
                    </p>
                  )}
                  <button
                    onClick={submit}
                    disabled={loading || !stepAnswer.trim()}
                    className="w-full bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-40
 text-on-accent rounded-xl py-3 text-sm font-medium transition-all"
                  >
                    {loading ? t("Verifying...") : t("Continue")}
                  </button>
                </>
              )}

              {pendingAuthStep.kind === "pattern" && (
                <>
                  <p className="text-center text-xs text-vault-muted">
                    {t("Draw your pattern")}
                  </p>
                  <div className="flex justify-center">
                    <PatternInput onChange={submitPattern} size={220} />
                  </div>
                  {error && (
                    <p className="text-vault-danger text-xs px-1 fade-in text-center">
                      {error}
                    </p>
                  )}
                </>
              )}

              {pendingAuthStep.kind === "security_question" && (
                <>
                  <p className="text-sm text-vault-text px-1">
                    {pendingAuthStep.question}
                  </p>
                  <input
                    ref={inputRef}
                    type="text"
                    value={stepAnswer}
                    onChange={(e) => setStepAnswer(e.target.value)}
                    onKeyDown={(e) => e.key === "Enter" && submit()}
                    placeholder={t("Your answer")}
                    className="w-full bg-vault-card border border-vault-border rounded-xl px-4 py-3
 text-vault-text text-sm placeholder:text-vault-muted
 focus:border-vault-accent/60 focus:outline-none transition-colors"
                    disabled={loading}
                  />
                  {error && (
                    <p className="text-vault-danger text-xs px-1 fade-in">
                      {error}
                    </p>
                  )}
                  <button
                    onClick={submit}
                    disabled={loading || !stepAnswer.trim()}
                    className="w-full bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-40
 text-on-accent rounded-xl py-3 text-sm font-medium transition-all"
                  >
                    {loading ? t("Verifying...") : t("Continue")}
                  </button>
                </>
              )}
            </div>
          )}
        </div>

        <div className="flex items-center justify-center gap-4 mt-5">
          <p className="text-center text-vault-muted text-xs">
            {t("No internet. No cloud. No traces.")}
          </p>
        </div>

        {!onStep && (
          <button
            onClick={onOpenRecovery}
            className="w-full flex items-center justify-center gap-1.5 text-xs text-vault-muted
 hover:text-vault-accent transition-colors mt-3"
          >
            <IconLifeBuoy className="w-3.5 h-3.5" />
            {t("Lost access? Recover with emergency shares")}
          </button>
        )}
      </div>
    </div>
  );
}

function StepIcon({ kind }: { kind: StepInfo["kind"] }) {
  if (kind === "pattern") return <IconShield className="w-3.5 h-3.5" />;
  if (kind === "security_question")
    return <IconHelpCircle className="w-3.5 h-3.5" />;
  return <IconKeyRound className="w-3.5 h-3.5" />;
}
