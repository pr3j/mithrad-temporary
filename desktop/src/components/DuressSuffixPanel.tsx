// src/components/DuressSuffixPanel.tsx
// Configure the two covert duress features:
//
// 1. DURESS WORD, a secret word that fires no matter where it appears
// in the unlock field, as long as the REST of the input is your real
// master password. The rest of the input must be the real password
// because the word executes your chaos sequence (from vault creation):
// swaps physically exchange tiers, wipes truly destroy that tier, and
// then the vault opens normally, nothing suspicious on screen.
//
// 2. REVEAL GESTURE, with a gesture configured, a WRONG master password
// no longer shows an error: it "opens" a fresh, fully-locked, empty
// vault and hides the real one (untouched on disk). The coerced user
// sees a normal-looking empty vault; only the secret gesture, typed
// or drawn into the normal unlock field, looking like just another
// unlock attempt, brings the real passwords back.
//
// Both configure and clear require the current master password, the
// backend enforces this too, this UI just makes the reason visible instead
// of a bare "current password" field with no explanation.

import { useState, useEffect } from "react";
import {
  IconAlertTriangle,
  IconCheck,
  IconEyeOff,
  IconLock,
  IconShieldAlert,
  IconTrash2,
} from "../lib/icons";
import PatternInput from "./PatternInput";
import * as api from "../lib/tauri-bridge";
import { useI18n } from "../lib/i18n";

type GestureKind = Exclude<api.GestureStatus["kind"], null>;

export default function DuressSuffixPanel() {
  const { t } = useI18n();
  const [configured, setConfigured] = useState<boolean | null>(null);
  const [password, setPassword] = useState("");
  const [suffix, setSuffix] = useState(""); // duress word (single word, no separators)
  const [confirmSuffix, setConfirmSuffix] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [success, setSuccess] = useState<string | null>(null);
  const [confirmClear, setConfirmClear] = useState(false);
  const [clearPassword, setClearPassword] = useState("");

  // Gesture state
  const [gestureStatus, setGestureStatus] = useState<api.GestureStatus | null>(
    null,
  );
  const [gKind, setGKind] = useState<GestureKind>("pattern");
  const [gValue, setGValue] = useState("");
  const [gConfirm, setGConfirm] = useState("");
  const [gConfirmClear, setGConfirmClear] = useState(false);
  const [gClearPassword, setGClearPassword] = useState("");

  const load = () => {
    api
      .duressSuffixConfigured()
      .then(setConfigured)
      .catch(() => {});
    api
      .gestureStatus()
      .then(setGestureStatus)
      .catch(() => {});
  };
  useEffect(load, []);

  const reset = () => {
    setPassword("");
    setSuffix("");
    setConfirmSuffix("");
  };

  const resetGesture = () => {
    setGValue("");
    setGConfirm("");
    setGClearPassword("");
    setGConfirmClear(false);
  };

  // Duress word rules (mirrors the backend's real validation)
  // The backend (auth_chain.rs DuressConfig::create + configure_duress_suffix)
  // enforces these; surfacing them live here means no surprise errors.
  const wordHasSymbol = /[^\p{L}\p{N}]/u.test(suffix); // letters+digits only
  const wordTooShort = suffix.length > 0 && suffix.length < 3;
  // The word must not be a standalone word of the real password (the backend
  // refuses it, every normal login would otherwise fire the duress sequence).
  const wordInPassword =
    suffix.length > 0 &&
    password.split(/[^\p{L}\p{N}]+/u).some((w) => w === suffix);
  const wordValid = suffix.length >= 3 && !wordHasSymbol && !wordInPassword;

  const configure = async () => {
    setError(null);
    setSuccess(null);
    if (!password) {
      setError(t("Enter your current master password."));
      return;
    }
    if (!suffix) {
      setError(t("Enter a duress word."));
      return;
    }
    if (suffix !== confirmSuffix) {
      setError(t("Word and confirmation don't match."));
      return;
    }
    if (wordHasSymbol) {
      setError(
        t(
          "The duress word must be a single word, letters and digits only, no spaces or punctuation.",
        ),
      );
      return;
    }
    if (wordTooShort) {
      setError(
        t(
          "Use at least 3 characters, anything shorter may fire by accident during normal typing.",
        ),
      );
      return;
    }
    if (wordInPassword) {
      setError(
        t(
          "Your real password contains this word, every normal login would trigger the duress sequence. Choose a different word.",
        ),
      );
      return;
    }
    setBusy(true);
    try {
      await api.configureDuressSuffix(suffix, password);
      setSuccess(t("Duress word configured."));
      reset();
      load();
    } catch (e: any) {
      setError(String(e));
    } finally {
      setBusy(false);
    }
  };

  const clear = async () => {
    setError(null);
    if (!clearPassword) {
      setError(t("Enter your current master password to disable this."));
      return;
    }
    setBusy(true);
    try {
      await api.clearDuressSuffix(clearPassword);
      setSuccess(t("Duress word removed."));
      setConfirmClear(false);
      setClearPassword("");
      load();
    } catch (e: any) {
      setError(String(e));
    } finally {
      setBusy(false);
    }
  };

  const configureGesture = async () => {
    setError(null);
    setSuccess(null);
    if (!gValue) {
      setError(
        gKind === "pattern"
          ? t("Draw your gesture on the grid.")
          : t("Enter your gesture."),
      );
      return;
    }
    if (gKind !== "pattern" && gValue !== gConfirm) {
      setError(t("Gesture and confirmation don't match."));
      return;
    }
    setBusy(true);
    try {
      await api.configureGesture(gKind, gValue, password);
      setSuccess(t("Reveal gesture configured."));
      resetGesture();
      load();
    } catch (e: any) {
      setError(String(e));
    } finally {
      setBusy(false);
    }
  };

  const clearGesture = async () => {
    setError(null);
    if (!gClearPassword) {
      setError(t("Enter your current master password to remove the gesture."));
      return;
    }
    setBusy(true);
    try {
      await api.clearGesture(gClearPassword);
      setSuccess(t("Reveal gesture removed."));
      resetGesture();
      load();
    } catch (e: any) {
      setError(String(e));
    } finally {
      setBusy(false);
    }
  };

  const gestureReady = password.trim().length > 0 && gValue.trim().length > 0;

  return (
    <div className="space-y-4 fade-in">
      {/* Duress suffix */}
      <div className="bg-vault-card border border-vault-border rounded-xl px-4 py-3">
        <p className="text-xs text-vault-muted leading-relaxed">
          {t(
            "A secret word that fires no matter where it appears in the unlock field, start, middle, or end. The REST of the input must be your real master password: the word executes your chaos sequence (swaps physically exchange tiers, wipes truly destroy that tier), then the vault opens normally. Nothing on screen looks suspicious.",
          )}
        </p>
      </div>

      {/* Word rules, what's legitimate here and what breaks it */}
      <div className="bg-vault-card border border-vault-border rounded-xl px-4 py-3 space-y-2">
        <p className="text-xs font-medium text-vault-text">
          {t("Duress word rules")}
        </p>
        <p className="text-xs text-vault-muted leading-relaxed">
          <span className="text-vault-ok">{t("Works:")}</span>{" "}
          {t("letters and digits only, as one unbroken word,")}{" "}
          <span className="font-mono text-vault-text">d00m666</span>{" "}
          {t(
            "is a valid duress word. Accented and non-Latin letters work too.",
          )}
        </p>
        <p className="text-xs text-vault-muted leading-relaxed">
          <span className="text-vault-danger">{t("Rejected:")}</span>{" "}
          {t("any symbol or separator,")}
          <span className="font-mono text-vault-text"> d00m666#</span>,{" "}
          <span className="font-mono text-vault-text">doom-666</span>,{" "}
          <span className="font-mono text-vault-text">{t("two words")}</span>
          {". "}
          {t(
            "The unlock field is split into words on every character that is not a letter or digit, and only whole words are matched. That is also why the word cannot be one of the words in your real password. Typing it glued inside a larger word like",
          )}{" "}
          <span className="font-mono text-vault-text">myd00m666x</span>{" "}
          {t("will not fire it.")}
        </p>
        <p className="text-xs text-vault-muted leading-relaxed">
          <span className="text-vault-warn">{t("Tip:")}</span>{" "}
          {t(
            "symbols are still fine in your real password. When triggering, type the duress word separated by spaces (before, after, or both), one adjacent separator is consumed, everything else is kept.",
          )}
        </p>
      </div>

      {configured && (
        <div className="bg-vault-ok/5 border border-vault-ok/20 rounded-xl px-4 py-3 flex items-center gap-3">
          <IconEyeOff className="w-5 h-5 text-vault-ok shrink-0" />
          <div className="flex-1">
            <p className="text-sm text-vault-text">
              {t("Duress word is configured")}
            </p>
            <p className="text-xs text-vault-muted">
              {t("The word itself is never shown again once saved.")}
            </p>
          </div>
        </div>
      )}

      <div className="bg-vault-surface border border-vault-border rounded-xl p-4 space-y-4">
        <p className="text-sm font-medium text-vault-text flex items-center gap-2">
          <IconShieldAlert className="w-4 h-4 text-vault-muted" />
          {configured ? t("Replace duress word") : t("Set up duress word")}
        </p>

        <div>
          <label className="text-xs text-vault-muted">
            {t("Current master password")}
          </label>
          <input
            type="password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2 mt-1
 text-vault-text text-sm focus:border-vault-accent/60 focus:outline-none"
          />
        </div>
        <div className="grid grid-cols-2 gap-3">
          <div>
            <label className="text-xs text-vault-muted">
              {t("New duress word (single word)")}
            </label>
            <input
              type="password"
              value={suffix}
              onChange={(e) => setSuffix(e.target.value)}
              className={`w-full bg-vault-card border rounded-xl px-3 py-2 mt-1
 text-vault-text text-sm focus:outline-none
 ${
   suffix.length === 0 || wordValid
     ? "border-vault-border focus:border-vault-accent/60"
     : "border-vault-danger/60"
 }`}
            />
            {/* Live validity, same rules the backend enforces, shown early. */}
            {wordHasSymbol && (
              <p className="text-[11px] text-vault-danger mt-1">
                {t(
                  "Symbols and separators aren't allowed, letters and digits only.",
                )}
              </p>
            )}
            {wordTooShort && !wordHasSymbol && (
              <p className="text-[11px] text-vault-warn mt-1">
                {t(
                  "At least 3 characters, shorter risks firing by accident while typing.",
                )}
              </p>
            )}
            {wordInPassword && (
              <p className="text-[11px] text-vault-danger mt-1">
                {t(
                  "This word is part of your real password, it would fire on every normal login.",
                )}
              </p>
            )}
            {wordValid && (
              <p className="text-[11px] text-vault-ok mt-1 flex items-center gap-1">
                <IconCheck className="w-3 h-3" /> {t("Valid duress word")}
              </p>
            )}
          </div>
          <div>
            <label className="text-xs text-vault-muted">
              {t("Confirm word")}
            </label>
            <input
              type="password"
              value={confirmSuffix}
              onChange={(e) => setConfirmSuffix(e.target.value)}
              className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2 mt-1
 text-vault-text text-sm focus:border-vault-accent/60 focus:outline-none"
            />
          </div>
        </div>

        <button
          onClick={configure}
          disabled={busy}
          className="w-full bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-40
 text-on-accent rounded-xl py-2.5 text-sm font-medium transition-all
 flex items-center justify-center gap-2"
        >
          <IconLock className="w-4 h-4" />
          {busy
            ? t("Saving...")
            : configured
              ? t("Replace Word")
              : t("Configure Word")}
        </button>

        {configured && (
          <>
            {!confirmClear ? (
              <button
                onClick={() => setConfirmClear(true)}
                className="w-full flex items-center justify-center gap-1.5 text-xs text-vault-danger
 hover:bg-vault-danger/5 rounded-lg px-3 py-2 transition-colors"
              >
                <IconTrash2 className="w-3.5 h-3.5" /> {t("Remove duress word")}
              </button>
            ) : (
              <div className="space-y-2">
                <p className="text-xs text-vault-danger text-center">
                  {t(
                    "Removing this disables the duress word until you set it up again.",
                  )}
                </p>
                <input
                  type="password"
                  placeholder={t("Current master password")}
                  value={clearPassword}
                  onChange={(e) => setClearPassword(e.target.value)}
                  className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2
 text-vault-text text-sm focus:border-vault-accent/60 focus:outline-none"
                />
                <div className="flex items-center justify-center gap-3 text-xs">
                  <button
                    onClick={clear}
                    disabled={busy}
                    className="text-vault-danger underline"
                  >
                    {t("Yes, remove it")}
                  </button>
                  <button
                    onClick={() => {
                      setConfirmClear(false);
                      setClearPassword("");
                    }}
                    className="text-vault-muted underline"
                  >
                    {t("Cancel")}
                  </button>
                </div>
              </div>
            )}
          </>
        )}
      </div>

      {/* Reveal gesture */}
      <div className="bg-vault-card border border-vault-border rounded-xl px-4 py-3">
        <p className="text-xs text-vault-muted leading-relaxed">
          {t(
            "With a gesture configured, a wrong master password no longer shows an error, the app opens a fresh, empty, locked vault and hides the real one (completely untouched on disk). Anyone watching sees a normal empty vault. Entering your secret gesture into the normal unlock field, it looks like just another unlock attempt, brings the real passwords back.",
          )}
        </p>
      </div>

      {gestureStatus?.configured && (
        <div className="bg-vault-ok/5 border border-vault-ok/20 rounded-xl px-4 py-3 flex items-center gap-3">
          <IconEyeOff className="w-5 h-5 text-vault-ok shrink-0" />
          <div className="flex-1">
            <p className="text-sm text-vault-text">
              {gestureStatus.kind === "pattern"
                ? t("Reveal gesture is configured (pattern)")
                : gestureStatus.kind === "security_question"
                  ? t("Reveal gesture is configured (phrase)")
                  : t("Reveal gesture is configured (typed)")}
            </p>
            <p className="text-xs text-vault-muted">
              {t("The gesture itself is never shown again once saved.")}
            </p>
          </div>
        </div>
      )}

      <div className="bg-vault-surface border border-vault-border rounded-xl p-4 space-y-4">
        <p className="text-sm font-medium text-vault-text flex items-center gap-2">
          <IconShieldAlert className="w-4 h-4 text-vault-muted" />
          {gestureStatus?.configured
            ? t("Replace reveal gesture")
            : t("Set up reveal gesture")}
        </p>

        {/* Gesture kind picker */}
        <div className="grid grid-cols-3 gap-2">
          {(["pattern", "password", "security_question"] as GestureKind[]).map(
            (k) => (
              <button
                key={k}
                onClick={() => {
                  setGKind(k);
                  setGValue("");
                  setGConfirm("");
                }}
                className={`rounded-xl border py-2 px-2 text-xs transition-all
 ${
   gKind === k
     ? "border-vault-accent/60 bg-vault-accent/5 text-vault-accent"
     : "border-vault-border text-vault-muted hover:text-vault-text"
 }`}
              >
                {k === "pattern"
                  ? t("Drawn pattern")
                  : k === "password"
                    ? t("Typed word")
                    : t("Secret phrase")}
              </button>
            ),
          )}
        </div>

        <div>
          <label className="text-xs text-vault-muted">
            {t("Current master password")}
          </label>
          <input
            type="password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2 mt-1
 text-vault-text text-sm focus:border-vault-accent/60 focus:outline-none"
          />
        </div>

        {gKind === "pattern" ? (
          <div className="flex justify-center">
            <PatternInput
              confirmMode
              size={200}
              onChange={setGValue}
              onConfirmed={(p) => setGValue(p)}
            />
          </div>
        ) : (
          <div className={gKind === "password" ? "space-y-3" : "space-y-3"}>
            {gKind === "security_question" && (
              <p className="text-xs text-vault-muted">
                {t(
                  "A phrase only you would know. Matching ignores case and surrounding spaces.",
                )}
              </p>
            )}
            <div>
              <label className="text-xs text-vault-muted">
                {gKind === "password" ? t("Gesture") : t("Secret phrase")}
              </label>
              <input
                type="password"
                value={gValue}
                onChange={(e) => setGValue(e.target.value)}
                className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2 mt-1
 text-vault-text text-sm focus:border-vault-accent/60 focus:outline-none"
              />
            </div>
            <div>
              <label className="text-xs text-vault-muted">
                {t("Confirm gesture")}
              </label>
              <input
                type="password"
                value={gConfirm}
                onChange={(e) => setGConfirm(e.target.value)}
                className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2 mt-1
 text-vault-text text-sm focus:border-vault-accent/60 focus:outline-none"
              />
            </div>
          </div>
        )}

        <button
          onClick={configureGesture}
          disabled={busy || !gestureReady}
          className="w-full bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-40
 text-on-accent rounded-xl py-2.5 text-sm font-medium transition-all
 flex items-center justify-center gap-2"
        >
          <IconLock className="w-4 h-4" />
          {busy
            ? t("Saving...")
            : gestureStatus?.configured
              ? t("Replace Gesture")
              : t("Configure Gesture")}
        </button>
        <p className="text-xs text-vault-muted leading-relaxed">
          {t(
            "The gesture cannot be your master password, and cannot contain the duress word, the backend refuses both. Once set, a wrong password opens the empty decoy vault instead of showing an error, so make sure you remember the gesture before relying on it.",
          )}
        </p>

        {gestureStatus?.configured && (
          <>
            {!gConfirmClear ? (
              <button
                onClick={() => setGConfirmClear(true)}
                className="w-full flex items-center justify-center gap-1.5 text-xs text-vault-danger
 hover:bg-vault-danger/5 rounded-lg px-3 py-2 transition-colors"
              >
                <IconTrash2 className="w-3.5 h-3.5" />{" "}
                {t("Remove reveal gesture")}
              </button>
            ) : (
              <div className="space-y-2">
                <p className="text-xs text-vault-danger text-center">
                  {t(
                    "Removing this returns wrong passwords to the normal error message.",
                  )}
                </p>
                <input
                  type="password"
                  placeholder={t("Current master password")}
                  value={gClearPassword}
                  onChange={(e) => setGClearPassword(e.target.value)}
                  className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2
 text-vault-text text-sm focus:border-vault-accent/60 focus:outline-none"
                />
                <div className="flex items-center justify-center gap-3 text-xs">
                  <button
                    onClick={clearGesture}
                    disabled={busy}
                    className="text-vault-danger underline"
                  >
                    {t("Yes, remove it")}
                  </button>
                  <button
                    onClick={resetGesture}
                    className="text-vault-muted underline"
                  >
                    {t("Cancel")}
                  </button>
                </div>
              </div>
            )}
          </>
        )}
      </div>

      {/* Shared status / errors */}
      {success && (
        <div className="bg-vault-ok/5 border border-vault-ok/20 rounded-xl px-4 py-3 flex items-center gap-2">
          <IconCheck className="w-4 h-4 text-vault-ok shrink-0" />
          <p className="text-sm text-vault-text">{success}</p>
        </div>
      )}
      {error && (
        <p className="text-xs text-vault-danger flex items-start gap-1.5">
          <IconAlertTriangle className="w-3.5 h-3.5 shrink-0 mt-0.5" /> {error}
        </p>
      )}
    </div>
  );
}
