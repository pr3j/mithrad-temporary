// src/components/InlinePasswordGenerator.tsx
// Small generator panel used inside entry creation and entry editing.
// It lets you pick length and character sets right where you set the
// password, without jumping to the separate generator tab.
import { useState } from "react";
import { IconRefreshCw } from "../lib/icons";
import * as api from "../lib/tauri-bridge";
import type { PasswordOptions } from "../lib/tauri-bridge";
import { useI18n } from "../lib/i18n";
import NumberInput from "./NumberInput";

interface Props {
  onUse: (pw: string) => void;
}

export default function InlinePasswordGenerator({ onUse }: Props) {
  const { t } = useI18n();
  const [length, setLength] = useState(24);
  const [uppercase, setUppercase] = useState(true);
  const [lowercase, setLowercase] = useState(true);
  const [numbers, setNumbers] = useState(true);
  const [symbols, setSymbols] = useState(true);
  const [excludeAmbiguous, setExcludeAmbiguous] = useState(true);
  const [pinLength, setPinLength] = useState(6);
  const [words, setWords] = useState(5);
  const [mode, setMode] = useState<
    "random" | "pin" | "diceware" | "pronounceable"
  >("random");
  const [busy, setBusy] = useState(false);
  const [open, setOpen] = useState(false);

  const buildOpts = (): PasswordOptions => ({
    ...api.defaultPasswordOptions(),
    mode:
      mode === "diceware"
        ? "diceware"
        : mode === "pin"
          ? "pin"
          : mode === "pronounceable"
            ? "pronounceable"
            : "random",
    length,
    uppercase,
    lowercase,
    numbers,
    symbols,
    exclude: excludeAmbiguous ? "0O1lI" : undefined,
    word_count: words,
    pin_length: pinLength,
  });

  const generate = async () => {
    setBusy(true);
    try {
      if (mode === "diceware") {
        const w = await api.generateDiceware(words);
        const phrase = w.join("-");
        onUse(phrase);
      } else {
        const pw = await api.generatePassword(buildOpts());
        onUse(pw);
      }
    } catch {
      // keep old password on failure
    } finally {
      setBusy(false);
    }
  };

  if (!open) {
    return (
      <button
        onClick={() => setOpen(true)}
        className="text-xs text-vault-accent hover:underline flex items-center gap-1"
      >
        <IconRefreshCw className="w-3 h-3" />{" "}
        {t("Generator options (length, A-Z, a-z, 0-9, symbols...)")}
      </button>
    );
  }

  return (
    <div className="bg-vault-card border border-vault-border rounded-xl p-3 space-y-3">
      <div className="flex items-center justify-between">
        <p className="text-xs font-medium text-vault-text">
          {t("Generator options")}
        </p>
        <button
          onClick={() => setOpen(false)}
          className="text-xs text-vault-muted hover:text-vault-text"
        >
          {t("Hide")}
        </button>
      </div>

      <div className="flex gap-1.5">
        {(["random", "pin", "diceware", "pronounceable"] as const).map((m) => (
          <button
            key={m}
            onClick={() => setMode(m)}
            className={`flex-1 py-1.5 rounded-lg border text-xs transition-colors ${
              mode === m
                ? "bg-vault-accent/10 border-vault-accent/40 text-vault-accent"
                : "bg-vault-surface border-vault-border text-vault-muted hover:text-vault-text"
            }`}
          >
            {m === "random"
              ? t("Random")
              : m === "pin"
                ? t("PIN")
                : m === "diceware"
                  ? t("Words")
                  : t("Sayable")}
          </button>
        ))}
      </div>

      {mode === "random" && (
        <>
          <div>
            <div className="flex items-center justify-between mb-1">
              <label className="text-xs text-vault-muted">{t("Length")}</label>
              <NumberInput
                min={1}
                max={4096}
                value={length}
                onCommit={setLength}
                ariaLabel={t("Length")}
                className="w-20 bg-vault-surface border border-vault-border rounded-lg px-2 py-1 text-xs text-end text-vault-text font-mono focus:border-vault-accent/60 focus:outline-none"
              />
            </div>
            <input
              type="range"
              min={1}
              max={4096}
              value={length}
              onChange={(e) => setLength(Number(e.target.value))}
              className="w-full accent-vault-accent"
            />
          </div>
          <div className="grid grid-cols-2 gap-1.5">
            <MiniToggle
              active={uppercase}
              label={t("A-Z Uppercase")}
              onClick={() => setUppercase((v) => !v)}
            />
            <MiniToggle
              active={lowercase}
              label={t("a-z Lowercase")}
              onClick={() => setLowercase((v) => !v)}
            />
            <MiniToggle
              active={numbers}
              label={t("0-9 Numbers")}
              onClick={() => setNumbers((v) => !v)}
            />
            <MiniToggle
              active={symbols}
              label={t("!@# Symbols")}
              onClick={() => setSymbols((v) => !v)}
            />
          </div>
          <MiniToggle
            active={excludeAmbiguous}
            label={t("Skip lookalikes (0, O, 1, l, I)")}
            onClick={() => setExcludeAmbiguous((v) => !v)}
          />
        </>
      )}

      {mode === "pin" && (
        <div>
          <div className="flex items-center justify-between mb-1">
            <label className="text-xs text-vault-muted">{t("Digits")}</label>
            <NumberInput
              min={1}
              max={4096}
              value={pinLength}
              onCommit={setPinLength}
              ariaLabel={t("Digits")}
              className="w-20 bg-vault-surface border border-vault-border rounded-lg px-2 py-1 text-xs text-end text-vault-text font-mono focus:border-vault-accent/60 focus:outline-none"
            />
          </div>
          <input
            type="range"
            min={1}
            max={4096}
            value={pinLength}
            onChange={(e) => setPinLength(Number(e.target.value))}
            className="w-full accent-vault-accent"
          />
        </div>
      )}

      {mode === "diceware" && (
        <div>
          <div className="flex items-center justify-between mb-1">
            <label className="text-xs text-vault-muted">{t("Words")}</label>
            <NumberInput
              min={1}
              max={64}
              value={words}
              onCommit={setWords}
              ariaLabel={t("Words")}
              className="w-16 bg-vault-surface border border-vault-border rounded-lg px-2 py-1 text-xs text-end text-vault-text font-mono focus:border-vault-accent/60 focus:outline-none"
            />
          </div>
          <input
            type="range"
            min={1}
            max={64}
            value={words}
            onChange={(e) => setWords(Number(e.target.value))}
            className="w-full accent-vault-accent"
          />
        </div>
      )}

      {mode === "pronounceable" && (
        <div>
          <div className="flex items-center justify-between mb-1">
            <label className="text-xs text-vault-muted">{t("Length")}</label>
            <NumberInput
              min={4}
              max={4096}
              value={length}
              onCommit={setLength}
              ariaLabel={t("Length")}
              className="w-16 bg-vault-surface border border-vault-border rounded-lg px-2 py-1 text-xs text-end text-vault-text font-mono focus:border-vault-accent/60 focus:outline-none"
            />
          </div>
          <input
            type="range"
            min={4}
            max={4096}
            value={length}
            onChange={(e) => setLength(Number(e.target.value))}
            className="w-full accent-vault-accent"
          />
          <p className="text-[11px] text-vault-muted mt-1">
            {t("Easy to say and type, alternating consonants and vowels.")}
          </p>
        </div>
      )}

      <button
        onClick={generate}
        disabled={busy}
        className="w-full flex items-center justify-center gap-2 bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-50 text-on-accent rounded-xl py-2 text-xs font-medium transition-colors"
      >
        <IconRefreshCw
          className={`w-3.5 h-3.5 ${busy ? "animate-spin" : ""}`}
        />
        {busy ? t("Generating...") : t("Generate and fill in")}
      </button>
    </div>
  );
}

function MiniToggle({
  active,
  label,
  onClick,
}: {
  active: boolean;
  label: string;
  onClick: () => void;
}) {
  return (
    <button
      onClick={onClick}
      className={`flex items-center gap-2 px-2.5 py-1.5 rounded-lg border text-xs transition-all text-start ${
        active
          ? "bg-vault-accent/10 border-vault-accent/40 text-vault-accent"
          : "bg-vault-surface border-vault-border text-vault-muted hover:text-vault-text"
      }`}
    >
      <span
        className={`w-3 h-3 rounded-full border-2 flex items-center justify-center shrink-0 ${
          active ? "border-vault-accent bg-vault-accent" : "border-vault-muted"
        }`}
      >
        {active && <span className="w-1 h-1 rounded-full bg-white" />}
      </span>
      {label}
    </button>
  );
}
