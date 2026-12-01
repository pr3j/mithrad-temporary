// src/components/SecurityChainPanel.tsx
// Manage the multi-step auth chain: view existing steps, add a new
// password / pattern / security-question step, or remove an existing one
// (step 0, the master password, can only be changed via Change Master
// Password, it can never be removed entirely).

import { useState, useEffect, useCallback } from "react";
import {
  IconAlertTriangle,
  IconCheck,
  IconEye,
  IconEyeOff,
  IconHelpCircle,
  IconKeyRound,
  IconPlus,
  IconShield,
  IconTrash2,
  IconX,
} from "../lib/icons";
import * as api from "../lib/tauri-bridge";
import type { StepInfo } from "../lib/tauri-bridge";
import { useI18n } from "../lib/i18n";
import PatternInput from "./PatternInput";

const KIND_LABEL: Record<StepInfo["kind"], string> = {
  password: "Password",
  pattern: "Pattern",
  security_question: "Security Question",
};

function KindIcon({ kind }: { kind: StepInfo["kind"] }) {
  if (kind === "pattern") return <IconShield className="w-4 h-4" />;
  if (kind === "security_question")
    return <IconHelpCircle className="w-4 h-4" />;
  return <IconKeyRound className="w-4 h-4" />;
}

export default function SecurityChainPanel() {
  const { t } = useI18n();
  const [steps, setSteps] = useState<StepInfo[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [adding, setAdding] = useState<StepInfo["kind"] | null>(null);
  const [busy, setBusy] = useState(false);
  const [confirmRemove, setConfirmRemove] = useState<number | null>(null);

  const load = useCallback(() => {
    setLoading(true);
    api
      .listAuthSteps()
      .then(setSteps)
      .catch((e) => setError(String(e)))
      .finally(() => setLoading(false));
  }, []);

  useEffect(load, [load]);

  const remove = async (index: number) => {
    setBusy(true);
    setError(null);
    try {
      await api.removeAuthStep(index);
      setConfirmRemove(null);
      load();
    } catch (e: any) {
      setError(String(e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="space-y-4 fade-in">
      <div className="bg-vault-card border border-vault-border rounded-xl px-4 py-3">
        <p className="text-xs text-vault-muted leading-relaxed">
          {t(
            "Every step below must be answered correctly, in order, before the vault unlocks. A wrong answer at any step gives the same generic error, it never reveals which step failed.",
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

      {loading && (
        <div className="flex justify-center py-8">
          <span className="w-5 h-5 border-2 border-vault-muted border-t-vault-accent rounded-full animate-spin" />
        </div>
      )}

      {!loading && (
        <div className="space-y-2">
          {steps.map((step) => (
            <div
              key={step.index}
              className="flex items-center gap-3 bg-vault-surface border border-vault-border rounded-xl px-4 py-3"
            >
              <span
                className="w-6 h-6 rounded-full bg-vault-card border border-vault-border
 flex items-center justify-center text-xs text-vault-muted shrink-0"
              >
                {step.index + 1}
              </span>
              <KindIcon kind={step.kind} />
              <div className="flex-1 min-w-0">
                <p className="text-sm text-vault-text">
                  {t(KIND_LABEL[step.kind])}
                </p>
                {step.kind === "security_question" && (
                  <p className="text-xs text-vault-muted truncate">
                    {step.question}
                  </p>
                )}
                {step.index === 0 && (
                  <p className="text-xs text-vault-muted">
                    {t(
                      "This is your master password. Change it from Change Master Password.",
                    )}
                  </p>
                )}
              </div>
              {step.index > 0 && confirmRemove !== step.index && (
                <button
                  onClick={() => setConfirmRemove(step.index)}
                  disabled={busy}
                  className="text-vault-muted hover:text-vault-danger transition-colors shrink-0"
                >
                  <IconTrash2 className="w-4 h-4" />
                </button>
              )}
              {step.index > 0 && confirmRemove === step.index && (
                <div className="flex items-center gap-1.5 shrink-0">
                  <button
                    onClick={() => remove(step.index)}
                    disabled={busy}
                    className="text-xs text-vault-danger underline"
                  >
                    {t("Remove")}
                  </button>
                  <button
                    onClick={() => setConfirmRemove(null)}
                    className="text-xs text-vault-muted underline"
                  >
                    {t("Cancel")}
                  </button>
                </div>
              )}
            </div>
          ))}
        </div>
      )}

      {/* Add step */}
      {!adding && (
        <div className="grid grid-cols-3 gap-2">
          <AddStepButton
            icon={<IconKeyRound className="w-4 h-4" />}
            label={t("Password")}
            onClick={() => setAdding("password")}
          />
          <AddStepButton
            icon={<IconShield className="w-4 h-4" />}
            label={t("Pattern")}
            onClick={() => setAdding("pattern")}
          />
          <AddStepButton
            icon={<IconHelpCircle className="w-4 h-4" />}
            label={t("Security Q&A")}
            onClick={() => setAdding("security_question")}
          />
        </div>
      )}

      {adding && (
        <AddStepForm
          kind={adding}
          onCancel={() => setAdding(null)}
          onDone={() => {
            setAdding(null);
            load();
          }}
        />
      )}
    </div>
  );
}

function AddStepButton({
  icon,
  label,
  onClick,
}: {
  icon: React.ReactNode;
  label: string;
  onClick: () => void;
}) {
  return (
    <button
      onClick={onClick}
      className="flex flex-col items-center gap-2 bg-vault-surface border border-vault-border
 hover:border-vault-accent/40 rounded-xl py-4 text-xs text-vault-muted
 hover:text-vault-accent transition-colors"
    >
      {icon}
      <span className="flex items-center gap-1">
        <IconPlus className="w-3 h-3" /> {label}
      </span>
    </button>
  );
}

function AddStepForm({
  kind,
  onCancel,
  onDone,
}: {
  kind: StepInfo["kind"];
  onCancel: () => void;
  onDone: () => void;
}) {
  const [password, setPassword] = useState("");
  const { t } = useI18n();
  const [show, setShow] = useState(false);
  const [question, setQuestion] = useState("");
  const [answer, setAnswer] = useState("");
  const [pattern, setPattern] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const submit = async () => {
    setError(null);
    setBusy(true);
    try {
      if (kind === "password") {
        if (password.length < 4)
          throw new Error(t("Password must be at least 4 characters"));
        await api.addPasswordStep(password);
      } else if (kind === "pattern") {
        if (!pattern) throw new Error(t("Draw and confirm a pattern first"));
        await api.addPatternStep(pattern);
      } else {
        if (!question.trim() || !answer.trim())
          throw new Error(t("Question and answer are required"));
        await api.addSecurityQuestionStep(question, answer);
      }
      onDone();
    } catch (e: any) {
      setError(String(e?.message ?? e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="bg-vault-surface border border-vault-border rounded-xl p-4 space-y-4 fade-in">
      <div className="flex items-center justify-between">
        <p className="text-sm font-medium text-vault-text">
          {t("Add {kind} Step", { kind: t(KIND_LABEL[kind]) })}
        </p>
        <button
          onClick={onCancel}
          className="text-vault-muted hover:text-vault-text transition-colors"
        >
          <IconX className="w-4 h-4" />
        </button>
      </div>

      {kind === "password" && (
        <div className="relative">
          <input
            type={show ? "text" : "password"}
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            placeholder={t("New extra password")}
            className="w-full bg-vault-card border border-vault-border rounded-xl px-4 py-3 pe-12
 text-vault-text font-mono text-sm placeholder:text-vault-muted
 focus:border-vault-accent/60 focus:outline-none transition-colors"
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
      )}

      {kind === "pattern" && (
        <div className="flex flex-col items-center gap-3">
          <PatternInput
            confirmMode
            onChange={() => {}}
            onConfirmed={(p) => setPattern(p)}
            size={220}
          />
        </div>
      )}

      {kind === "security_question" && (
        <div className="space-y-2">
          <input
            value={question}
            onChange={(e) => setQuestion(e.target.value)}
            placeholder={t(
              "Question, for example: what was your first pet's name?",
            )}
            className="w-full bg-vault-card border border-vault-border rounded-xl px-4 py-3
 text-vault-text text-sm placeholder:text-vault-muted
 focus:border-vault-accent/60 focus:outline-none transition-colors"
          />
          <input
            value={answer}
            onChange={(e) => setAnswer(e.target.value)}
            placeholder={t("Answer")}
            className="w-full bg-vault-card border border-vault-border rounded-xl px-4 py-3
 text-vault-text text-sm placeholder:text-vault-muted
 focus:border-vault-accent/60 focus:outline-none transition-colors"
          />
          <p className="text-xs text-vault-muted">
            {t(
              "Answers ignore case and extra spaces, but otherwise must match exactly.",
            )}
          </p>
        </div>
      )}

      {error && <p className="text-xs text-vault-danger">{error}</p>}

      <div className="flex gap-2">
        <button
          onClick={onCancel}
          className="flex-1 bg-vault-card border border-vault-border text-vault-muted
 hover:text-vault-text rounded-xl py-2.5 text-sm transition-colors"
        >
          {t("Cancel")}
        </button>
        <button
          onClick={submit}
          disabled={busy || (kind === "pattern" && !pattern)}
          className="flex-1 bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-40
 text-on-accent rounded-xl py-2.5 text-sm font-medium transition-all"
        >
          {busy ? t("Saving...") : t("Add Step")}
        </button>
      </div>
    </div>
  );
}
