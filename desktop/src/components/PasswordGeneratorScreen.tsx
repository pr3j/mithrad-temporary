// src/components/PasswordGeneratorScreen.tsx
import { useState, useEffect, useCallback, useRef } from "react";
import {
  IconApple,
  IconArrowLeft,
  IconCheck,
  IconClock,
  IconCopy,
  IconDice1,
  IconHash,
  IconHistory,
  IconRefreshCw,
  IconShuffle,
  IconVolume2,
  IconX,
} from "../lib/icons";
import * as api from "../lib/tauri-bridge";
import type { PasswordOptions, GeneratorMode } from "../lib/tauri-bridge";
import { useI18n } from "../lib/i18n";
import NumberInput from "./NumberInput";

interface Props {
  onBack: () => void;
}

type ModeTab = { id: GeneratorMode; label: string; icon: React.ReactNode };

const MODES: ModeTab[] = [
  {
    id: "random",
    label: "Random",
    icon: <IconShuffle className="w-3.5 h-3.5" />,
  },
  {
    id: "diceware",
    label: "Diceware",
    icon: <IconDice1 className="w-3.5 h-3.5" />,
  },
  { id: "pin", label: "PIN", icon: <IconHash className="w-3.5 h-3.5" /> },
  {
    id: "pronounceable",
    label: "Pronounceable",
    icon: <IconVolume2 className="w-3.5 h-3.5" />,
  },
  {
    id: "apple_style",
    label: "Apple Style",
    icon: <IconApple className="w-3.5 h-3.5" />,
  },
];

export default function PasswordGeneratorScreen({ onBack }: Props) {
  const { t } = useI18n();
  const [opts, setOpts] = useState<PasswordOptions>(
    api.defaultPasswordOptions(),
  );
  const [password, setPassword] = useState("");
  const [words, setWords] = useState<string[]>([]);
  const [entropy, setEntropy] = useState(0);
  const [copied, setCopied] = useState(false);
  const [generating, setGen] = useState(false);
  const [showHistory, setShowHistory] = useState(false);
  // Session-only history, intentionally NOT persisted to disk.
  // Generated passwords are sensitive; storing them anywhere outside
  // the vault would defeat the purpose. Clear on app close.
  const [history, setHistory] = useState<
    Array<{ pw: string; entropy: number; ts: number }>
  >([]);
  const [historyCopied, setHistoryCopied] = useState<string | null>(null);

  const addToHistory = (pw: string, ent: number) => {
    if (!pw) return;
    setHistory((prev) =>
      [{ pw, entropy: ent, ts: Date.now() }, ...prev].slice(0, 50),
    );
  };

  const generate = useCallback(async () => {
    setGen(true);
    try {
      if (opts.mode === "diceware") {
        const w = await api.generateDiceware(opts.word_count);
        setWords(w);
        const phrase = w
          .map((word, i) => {
            let w = opts.capitalize
              ? word.charAt(0).toUpperCase() + word.slice(1)
              : word;
            if (i === w.length - 1 && opts.include_number)
              w += Math.floor(Math.random() * 10);
            return w;
          })
          .join(opts.separator);
        setPassword(phrase);
        const e = await api.passwordEntropy(phrase);
        setEntropy(e);
        addToHistory(phrase, e);
      } else {
        const pw = await api.generatePassword(opts);
        setPassword(pw);
        const e = await api.passwordEntropy(pw);
        setEntropy(e);
        setWords([]);
        addToHistory(pw, e);
      }
    } catch {}
    setGen(false);
  }, [opts]);

  // Auto-generate on mount and mode change
  useEffect(() => {
    generate();
  }, [opts.mode]);

  // Lets option panels regenerate after a state update has been applied,
  // so a freshly typed length is used rather than the previous value.
  const generateRef = useRef(generate);
  useEffect(() => {
    generateRef.current = generate;
  });
  const regenerateSoon = useCallback(() => {
    setTimeout(() => generateRef.current(), 0);
  }, []);

  const copy = async () => {
    try {
      await api.copyText(password);
      setCopied(true);
      setTimeout(() => setCopied(false), 1500);
    } catch {}
  };

  const strength = api.strengthLabel(entropy);

  return (
    <div className="h-screen bg-vault-bg flex flex-col">
      <header className="h-14 border-b border-vault-border flex items-center gap-3 px-5 bg-vault-surface shrink-0">
        <button
          onClick={onBack}
          aria-label={t("Back")}
          className="text-vault-muted hover:text-vault-text transition-colors"
        >
          <IconArrowLeft className="w-5 h-5 rtl:rotate-180" />
        </button>
        <h1 className="text-sm font-semibold text-vault-text flex-1">
          {t("Password Generator")}
        </h1>
        {history.length > 0 && (
          <button
            onClick={() => setShowHistory((v) => !v)}
            className={`flex items-center gap-1.5 text-xs border rounded-lg px-3 py-1.5 transition-colors
 ${
   showHistory
     ? "text-vault-accent border-vault-accent/40 bg-vault-accent/5"
     : "text-vault-muted border-vault-border hover:text-vault-text"
 }`}
          >
            <IconHistory className="w-3.5 h-3.5" />
            {t("History ({count})", { count: history.length })}
          </button>
        )}
      </header>

      <div className="flex-1 overflow-y-auto p-5">
        <div className="max-w-lg mx-auto space-y-5">
          {/* Mode tabs */}
          <div className="flex gap-1.5 bg-vault-surface border border-vault-border rounded-xl p-1">
            {MODES.map((m) => (
              <button
                key={m.id}
                onClick={() => setOpts((o) => ({ ...o, mode: m.id }))}
                className={`flex-1 flex items-center justify-center gap-1.5 py-2 rounded-lg text-xs font-medium transition-all
 ${
   opts.mode === m.id
     ? "bg-vault-accent text-on-accent"
     : "text-vault-muted hover:text-vault-text"
 }`}
              >
                {m.icon} <span className="hidden sm:inline">{t(m.label)}</span>
              </button>
            ))}
          </div>

          {/* Output */}
          <div className="bg-vault-surface border border-vault-border rounded-xl p-4 space-y-3">
            <div className="flex items-start justify-between gap-3">
              <p className="font-mono text-vault-text text-sm break-all leading-relaxed flex-1">
                {password || ", "}
              </p>
              <div className="flex gap-2 shrink-0">
                <button
                  onClick={generate}
                  disabled={generating}
                  aria-label={t("Regenerate password")}
                  className="bg-vault-card border border-vault-border hover:border-vault-accent/40
 text-vault-muted hover:text-vault-accent rounded-lg p-2 transition-colors"
                >
                  <IconRefreshCw
                    className={`w-4 h-4 ${generating ? "animate-spin" : ""}`}
                  />
                </button>
                <button
                  onClick={copy}
                  disabled={!password}
                  aria-label={t("Copy password")}
                  className="bg-vault-card border border-vault-border hover:border-vault-accent/40
 text-vault-muted hover:text-vault-text rounded-lg p-2 transition-colors"
                >
                  {copied ? (
                    <IconCheck className="w-4 h-4 text-vault-ok" />
                  ) : (
                    <IconCopy className="w-4 h-4" />
                  )}
                </button>
              </div>
            </div>

            {/* Diceware word chips */}
            {opts.mode === "diceware" && words.length > 0 && (
              <div className="flex flex-wrap gap-1.5 pt-1 border-t border-vault-border">
                {words.map((w, i) => (
                  <span
                    key={i}
                    className="bg-vault-card border border-vault-border rounded-lg
 px-2 py-0.5 text-xs font-mono text-vault-muted"
                  >
                    {i + 1}. {w}
                  </span>
                ))}
              </div>
            )}

            {/* Entropy bar */}
            <div className="space-y-1">
              <div className="flex items-center justify-between text-xs">
                <span className="text-vault-muted">{t("Strength")}</span>
                <span style={{ color: strength.color }} className="font-medium">
                  {t(strength.label)} · {t("{bits} bits", { bits: entropy.toFixed(0) })}
                </span>
              </div>
              <div className="h-1.5 bg-vault-card rounded-full overflow-hidden">
                <div
                  className="h-full rounded-full transition-all duration-500"
                  style={{
                    width: `${Math.min(100, (entropy / 128) * 100)}%`,
                    backgroundColor: strength.color,
                  }}
                />
              </div>
            </div>
          </div>

          {/* Options per mode */}
          {opts.mode === "random" && (
            <RandomOptions
              opts={opts}
              onChange={setOpts}
              onRegenerate={regenerateSoon}
            />
          )}
          {opts.mode === "diceware" && (
            <DicewareOptions
              opts={opts}
              onChange={setOpts}
              onRegenerate={regenerateSoon}
            />
          )}
          {opts.mode === "pin" && (
            <PinOptions
              opts={opts}
              onChange={setOpts}
              onRegenerate={regenerateSoon}
            />
          )}
          {opts.mode === "pronounceable" && (
            <PronounceableOptions
              opts={opts}
              onChange={setOpts}
              onRegenerate={regenerateSoon}
            />
          )}
          {opts.mode === "apple_style" && (
            <div className="bg-vault-surface border border-vault-border rounded-xl p-4 space-y-1">
              <p className="text-xs text-vault-muted">
                {t("Apple-style passwords follow this format:")}{" "}
                <span className="font-mono text-vault-text">
                  xxxxxx-xxxxxx-xxxxxx
                </span>
              </p>
              <p className="text-xs text-vault-muted">
                {t("Mixed case letters and digits, 3 groups of 6. No options to configure.")}
              </p>
            </div>
          )}

          {/* Session history panel */}
          {showHistory && history.length > 0 && (
            <div className="bg-vault-surface border border-vault-border rounded-xl overflow-hidden fade-in">
              <div className="flex items-center justify-between px-4 py-3 border-b border-vault-border">
                <p className="text-xs font-semibold text-vault-text flex items-center gap-2">
                  <IconHistory className="w-3.5 h-3.5 text-vault-muted" />
                  {t("Session history")}
                </p>
                <div className="flex items-center gap-2">
                  <p className="text-xs text-vault-muted">
                    {t("Cleared when you close the app.")}
                  </p>
                  <button
                    onClick={() => {
                      setHistory([]);
                      setShowHistory(false);
                    }}
                    className="text-vault-muted hover:text-vault-danger transition-colors"
                    title={t("Clear history")}
                    aria-label={t("Clear history")}
                  >
                    <IconX className="w-3.5 h-3.5" />
                  </button>
                </div>
              </div>
              <div className="max-h-64 overflow-y-auto divide-y divide-vault-border">
                {history.map((item, i) => {
                  const label = api.strengthLabel(item.entropy);
                  const isCopied = historyCopied === `${i}`;
                  return (
                    <div
                      key={i}
                      className="flex items-center gap-3 px-4 py-2.5 hover:bg-vault-card/50 transition-colors group"
                    >
                      <div className="flex-1 min-w-0">
                        <p className="font-mono text-vault-text text-xs truncate">
                          {item.pw}
                        </p>
                        <div className="flex items-center gap-2 mt-0.5">
                          <span className={`text-xs ${label.color}`}>
                            {t(label.label)}
                          </span>
                          <span className="text-xs text-vault-muted">
                            · {t("{bits} bits", { bits: Math.round(item.entropy) })}
                          </span>
                          <span className="text-xs text-vault-muted flex items-center gap-0.5">
                            <IconClock className="w-2.5 h-2.5" />
                            {new Date(item.ts).toLocaleTimeString([], {
                              hour: "2-digit",
                              minute: "2-digit",
                            })}
                          </span>
                        </div>
                      </div>
                      <button
                        onClick={async () => {
                          try {
                            await api.copyText(item.pw);
                            setHistoryCopied(`${i}`);
                            setTimeout(() => setHistoryCopied(null), 1500);
                          } catch {}
                        }}
                        aria-label={t("Copy password")}
                        className="opacity-0 group-hover:opacity-100 transition-opacity text-vault-muted hover:text-vault-text"
                      >
                        {isCopied ? (
                          <IconCheck className="w-3.5 h-3.5 text-vault-ok" />
                        ) : (
                          <IconCopy className="w-3.5 h-3.5" />
                        )}
                      </button>
                    </div>
                  );
                })}
              </div>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}

// Sub-option panels

function RandomOptions({
  opts,
  onChange,
  onRegenerate,
}: {
  opts: PasswordOptions;
  onChange: (o: PasswordOptions) => void;
  onRegenerate: () => void;
}) {
  const { t } = useI18n();
  const set = (patch: Partial<PasswordOptions>) => {
    onChange({ ...opts, ...patch });
  };

  return (
    <div className="bg-vault-surface border border-vault-border rounded-xl p-4 space-y-4">
      {/* Length slider */}
      <div>
        <div className="flex items-center justify-between mb-2 gap-3">
          <label className="text-xs text-vault-muted uppercase tracking-widest">
            {t("Length")}
          </label>
          <NumberInput
            min={1}
            max={4096}
            value={opts.length}
            onCommit={(n) => {
              set({ length: n });
              onRegenerate();
            }}
            ariaLabel={t("Length")}
            className="w-20 bg-vault-card border border-vault-border rounded-lg px-2 py-1 text-xs text-end text-vault-text font-mono focus:border-vault-accent/60 focus:outline-none"
          />
        </div>
        <input
          type="range"
          min={1}
          max={4096}
          value={opts.length}
          onChange={(e) => set({ length: parseInt(e.target.value) })}
          onMouseUp={onRegenerate}
          onTouchEnd={onRegenerate}
          className="w-full accent-vault-accent"
        />
        <div className="flex justify-between text-xs text-vault-muted mt-1">
          <span>1</span>
          <span className="text-vault-accent">4096</span>
        </div>
      </div>

      {/* Character set toggles */}
      <div className="grid grid-cols-2 gap-2">
        {[
          { key: "uppercase" as const, label: "A-Z Uppercase" },
          { key: "lowercase" as const, label: "a-z Lowercase" },
          { key: "numbers" as const, label: "0-9 Numbers" },
          { key: "symbols" as const, label: "!@# Symbols" },
        ].map(({ key, label }) => (
          <Toggle
            key={key}
            active={opts[key] as boolean}
            label={t(label)}
            onClick={() => {
              set({ [key]: !opts[key] });
              onRegenerate();
            }}
          />
        ))}
      </div>

      {/* Exclude ambiguous */}
      <Toggle
        active={opts.exclude === "0O1lI"}
        label={t("Exclude ambiguous (0, O, 1, l, I)")}
        onClick={() => {
          set({ exclude: opts.exclude ? undefined : "0O1lI" });
          onRegenerate();
        }}
      />
    </div>
  );
}

function DicewareOptions({
  opts,
  onChange,
  onRegenerate,
}: {
  opts: PasswordOptions;
  onChange: (o: PasswordOptions) => void;
  onRegenerate: () => void;
}) {
  const { t } = useI18n();
  const set = (patch: Partial<PasswordOptions>) =>
    onChange({ ...opts, ...patch });

  return (
    <div className="bg-vault-surface border border-vault-border rounded-xl p-4 space-y-4">
      <div>
        <div className="flex items-center justify-between mb-2 gap-3">
          <label className="text-xs text-vault-muted uppercase tracking-widest">
            {t("Words")}
          </label>
          <NumberInput
            min={1}
            max={64}
            value={opts.word_count}
            onCommit={(n) => {
              set({ word_count: n });
              onRegenerate();
            }}
            ariaLabel={t("Words")}
            className="w-20 bg-vault-card border border-vault-border rounded-lg px-2 py-1 text-xs text-end text-vault-text font-mono focus:border-vault-accent/60 focus:outline-none"
          />
        </div>
        <input
          type="range"
          min={1}
          max={64}
          value={opts.word_count}
          onChange={(e) => set({ word_count: parseInt(e.target.value) })}
          onMouseUp={onRegenerate}
          onTouchEnd={onRegenerate}
          className="w-full accent-vault-accent"
        />
      </div>

      <div>
        <label className="text-xs text-vault-muted uppercase tracking-widest block mb-2">
          {t("Separator")}
        </label>
        <div className="flex gap-2">
          {["-", " ", "_", ".", ""].map((sep) => (
            <button
              key={sep || "none"}
              onClick={() => {
                set({ separator: sep });
                onRegenerate();
              }}
              className={`px-3 py-1.5 rounded-lg border text-xs font-mono transition-colors
 ${
   opts.separator === sep
     ? "bg-vault-accent border-vault-accent text-on-accent"
     : "bg-vault-card border-vault-border text-vault-muted hover:text-vault-text"
 }`}
            >
              {sep === "" ? t("none") : sep === " " ? t("space") : sep}
            </button>
          ))}
        </div>
      </div>

      <div className="flex gap-3">
        <Toggle
          active={opts.capitalize}
          label={t("Capitalize words")}
          onClick={() => {
            set({ capitalize: !opts.capitalize });
            onRegenerate();
          }}
        />
        <Toggle
          active={opts.include_number}
          label={t("Append digit")}
          onClick={() => {
            set({ include_number: !opts.include_number });
            onRegenerate();
          }}
        />
      </div>

      <p className="text-xs text-vault-muted">
        {t("7,774-word EFF large wordlist, about 12.9 bits per word")}
      </p>
    </div>
  );
}

function PinOptions({
  opts,
  onChange,
  onRegenerate,
}: {
  opts: PasswordOptions;
  onChange: (o: PasswordOptions) => void;
  onRegenerate: () => void;
}) {
  const { t } = useI18n();
  const set = (patch: Partial<PasswordOptions>) =>
    onChange({ ...opts, ...patch });

  return (
    <div className="bg-vault-surface border border-vault-border rounded-xl p-4 space-y-3">
      <div>
        <div className="flex items-center justify-between mb-2 gap-3">
          <label className="text-xs text-vault-muted uppercase tracking-widest">
            {t("Digits")}
          </label>
          <NumberInput
            min={1}
            max={4096}
            value={opts.pin_length}
            onCommit={(n) => {
              set({ pin_length: n });
              onRegenerate();
            }}
            ariaLabel={t("Digits")}
            className="w-20 bg-vault-card border border-vault-border rounded-lg px-2 py-1 text-xs text-end text-vault-text font-mono focus:border-vault-accent/60 focus:outline-none"
          />
        </div>
        <input
          type="range"
          min={1}
          max={4096}
          value={opts.pin_length}
          onChange={(e) => set({ pin_length: parseInt(e.target.value) })}
          onMouseUp={onRegenerate}
          onTouchEnd={onRegenerate}
          className="w-full accent-vault-accent"
        />
        <div className="flex justify-between text-xs text-vault-muted mt-1">
          <span>1</span>
          <span className="text-vault-accent">4096</span>
        </div>
      </div>
    </div>
  );
}

function PronounceableOptions({
  opts,
  onChange,
  onRegenerate,
}: {
  opts: PasswordOptions;
  onChange: (o: PasswordOptions) => void;
  onRegenerate: () => void;
}) {
  const { t } = useI18n();
  const set = (patch: Partial<PasswordOptions>) =>
    onChange({ ...opts, ...patch });

  return (
    <div className="bg-vault-surface border border-vault-border rounded-xl p-4 space-y-3">
      <div>
        <div className="flex items-center justify-between mb-2 gap-3">
          <label className="text-xs text-vault-muted uppercase tracking-widest">
            {t("Length")}
          </label>
          <NumberInput
            min={4}
            max={4096}
            value={opts.length}
            onCommit={(n) => {
              set({ length: n });
              onRegenerate();
            }}
            ariaLabel={t("Length")}
            className="w-20 bg-vault-card border border-vault-border rounded-lg px-2 py-1 text-xs text-end text-vault-text font-mono focus:border-vault-accent/60 focus:outline-none"
          />
        </div>
        <input
          type="range"
          min={4}
          max={4096}
          value={opts.length}
          onChange={(e) => set({ length: parseInt(e.target.value) })}
          onMouseUp={onRegenerate}
          onTouchEnd={onRegenerate}
          className="w-full accent-vault-accent"
        />
        <div className="flex justify-between text-xs text-vault-muted mt-1">
          <span>4</span>
          <span className="text-vault-accent">4096</span>
        </div>
      </div>
      <p className="text-xs text-vault-muted">
        {t("Alternating consonant-vowel syllables, easy to say and remember.")}
      </p>
    </div>
  );
}

function Toggle({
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
      className={`flex items-center gap-2 px-3 py-2 rounded-xl border text-xs transition-all
 ${
   active
     ? "bg-vault-accent/10 border-vault-accent/40 text-vault-accent"
     : "bg-vault-card border-vault-border text-vault-muted hover:text-vault-text"
 }`}
    >
      <span
        className={`w-3.5 h-3.5 rounded-full border-2 flex items-center justify-center shrink-0
 ${active ? "border-vault-accent bg-vault-accent" : "border-vault-muted"}`}
      >
        {active && <span className="w-1.5 h-1.5 rounded-full bg-white" />}
      </span>
      {label}
    </button>
  );
}
