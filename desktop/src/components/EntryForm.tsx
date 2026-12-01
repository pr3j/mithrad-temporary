// src/components/EntryForm.tsx
import { useState, useCallback, useEffect } from "react";
import {
  IconArrowLeft,
  IconCheck,
  IconChevronDown,
  IconChevronUp,
  IconClock,
  IconCopy,
  IconEye,
  IconEyeOff,
  IconPlus,
  IconRefreshCw,
  IconX,
} from "../lib/icons";
import type {
  Tier,
  EntryKind,
  NewEntryRequest,
  CustomFieldInput,
} from "../lib/tauri-bridge";
import * as api from "../lib/tauri-bridge";
import { kindMeta } from "../lib/entry-kinds";
import EntryKindIcon from "./EntryKindIcon";
import MarkdownNotes from "./MarkdownNotes";
import InlinePasswordGenerator from "./InlinePasswordGenerator";
import { useI18n } from "../lib/i18n";

interface Props {
  defaultTier: Tier;
  defaultKind: EntryKind;
  onSave: (req: NewEntryRequest) => void;
  onCancel: () => void;
  loading: boolean;
}

type TotpKind = "totp" | "steam" | "yandex" | "motp";

const TIERS: { value: Tier; label: string; color: string }[] = [
  { value: "low", label: "Low", color: "text-vault-low" },
  { value: "mid", label: "Mid", color: "text-vault-mid" },
  { value: "high", label: "High", color: "text-vault-high" },
];

export default function EntryForm({
  defaultTier,
  defaultKind,
  onSave,
  onCancel,
  loading,
}: Props) {
  const { t } = useI18n();
  const meta = kindMeta(defaultKind);

  // Core fields
  const [tier, setTier] = useState<Tier>(defaultTier);
  const [folderId, setFolderId] = useState<string | undefined>();
  const [folders, setFolders] = useState<api.EntrySummary[]>([]);
  const [title, setTitle] = useState("");
  const [username, setUsername] = useState("");
  const [password, setPassword] = useState("");
  const [url, setUrl] = useState("");
  const [notes, setNotes] = useState("");
  const [tags, setTags] = useState("");
  const [favorite, setFavorite] = useState(false);
  const [expiryDays, setExpiryDays] = useState<number | undefined>();

  // Password UI
  const [showPw, setShowPw] = useState(false);
  const [genLoading, setGenLoading] = useState(false);
  const [copied, setCopied] = useState(false);
  const [entropy, setEntropy] = useState(0);

  // TOTP
  const [showTotp, setShowTotp] = useState(false);
  const [totpInput, setTotpInput] = useState("");
  const [totpPin, setTotpPin] = useState("");
  const [totpKind, setTotpKind] = useState<TotpKind>("totp");

  // Custom fields: pre-populate templates for this entry kind
  const [customFields, setCustomFields] = useState<CustomFieldInput[]>(
    meta.customFieldTemplates.map((t) => ({
      label: t.label,
      kind: t.kind,
      value: "",
    })),
  );
  const [showCustom, setShowCustom] = useState(
    meta.customFieldTemplates.length > 0,
  );

  // Password helpers

  // Load folder entries for the current tier so the user can assign this entry to one
  useEffect(() => {
    api
      .listEntries(tier)
      .then((entries) =>
        setFolders(entries.filter((e) => e.entry_kind === "folder")),
      )
      .catch(() => {});
  }, [tier]);

  const updatePassword = useCallback(async (pw: string) => {
    setPassword(pw);
    if (pw) {
      const e = await api.passwordEntropy(pw);
      setEntropy(e);
    } else {
      setEntropy(0);
    }
  }, []);

  const genPassword = async () => {
    setGenLoading(true);
    try {
      const pw = await api.generatePassword(api.defaultPasswordOptions());
      await updatePassword(pw);
    } finally {
      setGenLoading(false);
    }
  };

  const genPasswordInline = async (pw: string) => {
    setGenLoading(true);
    try {
      await updatePassword(pw);
    } finally {
      setGenLoading(false);
    }
  };

  const copyPw = async () => {
    try {
      await api.copyText(password);
      setCopied(true);
      setTimeout(() => setCopied(false), 1500);
    } catch {}
  };

  // Custom fields

  const addCustomField = () => {
    setCustomFields((f) => [...f, { label: "", kind: "text", value: "" }]);
  };

  const updateField = (i: number, patch: Partial<CustomFieldInput>) => {
    setCustomFields((f) =>
      f.map((field, idx) => (idx === i ? { ...field, ...patch } : field)),
    );
  };

  const removeField = (i: number) => {
    setCustomFields((f) => f.filter((_, idx) => idx !== i));
  };

  // Submit

  const submit = () => {
    const needsPassword = meta.fields.password;
    if (!title.trim()) return;
    if (needsPassword && !password) return;

    const req: NewEntryRequest = {
      tier,
      entry_kind: defaultKind,
      folder_id: folderId,
      title: title.trim(),
      username: username.trim(),
      password: needsPassword ? password : "",
      url: url.trim(),
      notes: notes.trim() || undefined,
      tags: tags
        .split(",")
        .map((t) => t.trim())
        .filter(Boolean),
      favorite,
      expiry_days: needsPassword ? expiryDays : undefined,
      custom_fields: customFields.filter((f) => f.label.trim()),
      totp_input: showTotp && totpInput.trim() ? totpInput.trim() : undefined,
      totp_pin:
        totpKind === "yandex" || totpKind === "motp" ? totpPin : undefined,
      totp_kind: showTotp && totpInput.trim() ? totpKind : undefined,
    };

    onSave(req);
  };

  const strength = api.strengthLabel(entropy);
  const canSubmit =
    title.trim().length > 0 && (!meta.fields.password || password.length > 0);

  return (
    <div className="h-screen bg-vault-bg flex flex-col">
      <header className="h-14 border-b border-vault-border flex items-center gap-3 px-5 bg-vault-surface shrink-0">
        <button
          onClick={onCancel}
          className="text-vault-muted hover:text-vault-text transition-colors"
        >
          <IconArrowLeft className="w-5 h-5 rtl:rotate-180" />
        </button>
        <EntryKindIcon kind={defaultKind} className="w-4 h-4" />
        <h1 className="text-sm font-semibold text-vault-text">
          {t("New {kind}", { kind: t(meta.label) })}
        </h1>
      </header>

      <div className="flex-1 overflow-y-auto p-5">
        <div className="max-w-lg mx-auto space-y-4">
          {/* Tier selector */}
          <div>
            <Label>{t("Tier")}</Label>
            <div className="flex gap-2">
              {TIERS.map((opt) => (
                <button
                  key={opt.value}
                  onClick={() => setTier(opt.value)}
                  className={`flex-1 py-2.5 rounded-xl border text-sm font-medium transition-all
 ${
   tier === opt.value
     ? `${opt.color} bg-vault-card border-vault-border`
     : "text-vault-muted bg-vault-surface border-vault-border hover:border-vault-accent/30"
 }`}
                >
                  {t(opt.label)}
                </button>
              ))}
            </div>
          </div>
          {/* Folder assignment (only shown if folders exist in this tier) */}
          {folders.length > 0 && defaultKind !== "folder" && (
            <Field label={t("Add to Folder")}>
              <select
                value={folderId ?? ""}
                onChange={(e) => setFolderId(e.target.value || undefined)}
                className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2.5
 text-vault-text text-sm focus:border-vault-accent focus:outline-none"
              >
                <option value="">{t("No folder (unfiled)")}</option>
                {folders.map((f) => (
                  <option key={f.id} value={f.id}>
                    {f.title}
                  </option>
                ))}
              </select>
            </Field>
          )}
          {/* Title */}
          <Field label={t("Title *")}>
            <input
              value={title}
              onChange={(e) => setTitle(e.target.value)}
              placeholder={t("e.g. Gmail, Bank, Server...")}
              className={inputCls}
            />
          </Field>
          {/* Username (conditionally labelled per kind) */}
          {meta.fields.username && (
            <Field label={t(meta.fields.usernameLabel)}>
              <input
                value={username}
                onChange={(e) => setUsername(e.target.value)}
                placeholder={t(meta.fields.usernameLabel)}
                className={inputCls}
              />
            </Field>
          )}
          {/* Password (conditionally labelled per kind) */}
          {meta.fields.password && (
            <Field label={`${t(meta.fields.passwordLabel)} *`}>
              <div className="space-y-2">
                <div className="relative flex gap-2">
                  <div className="relative flex-1">
                    <input
                      value={password}
                      onChange={(e) => updatePassword(e.target.value)}
                      type={showPw ? "text" : "password"}
                      placeholder={t("Password")}
                      className={`${inputCls} pe-10 font-mono`}
                    />
                    <button
                      type="button"
                      onClick={() => setShowPw((v) => !v)}
                      className="absolute end-3 top-1/2 -translate-y-1/2 text-vault-muted hover:text-vault-text"
                    >
                      {showPw ? (
                        <IconEyeOff className="w-4 h-4" />
                      ) : (
                        <IconEye className="w-4 h-4" />
                      )}
                    </button>
                  </div>
                  <IconBtn
                    onClick={genPassword}
                    disabled={genLoading}
                    title={t("Generate password")}
                  >
                    <IconRefreshCw
                      className={`w-4 h-4 ${genLoading ? "animate-spin" : ""}`}
                    />
                  </IconBtn>
                  <IconBtn
                    onClick={copyPw}
                    disabled={!password}
                    title={t("Copy")}
                  >
                    {copied ? (
                      <IconCheck className="w-4 h-4 text-vault-ok" />
                    ) : (
                      <IconCopy className="w-4 h-4" />
                    )}
                  </IconBtn>
                </div>

                {/* Entropy bar */}
                {password && (
                  <div className="space-y-1">
                    <div className="flex justify-between text-xs">
                      <span className="text-vault-muted">{t("Strength")}</span>
                      <span style={{ color: strength.color }}>
                        {t(strength.label)} / {entropy.toFixed(0)}{" "}
                        {t("bits")}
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
                )}

                <InlinePasswordGenerator onUse={genPasswordInline} />
              </div>
            </Field>
          )}{" "}
          {/* end meta.fields.password */}
          {/* URL (only for kinds that have it) */}
          {meta.fields.url && (
            <Field label={t("URL")}>
              <input
                value={url}
                onChange={(e) => setUrl(e.target.value)}
                placeholder="https://example.com"
                className={inputCls}
              />
            </Field>
          )}
          {/* Expiry (only relevant when there's a password) */}
          {meta.fields.password && (
            <Field label={t("Password Expiry")}>
              <div className="flex gap-2 flex-wrap">
                {[undefined, 30, 60, 90, 180, 365].map((d) => (
                  <button
                    key={d ?? "none"}
                    onClick={() => setExpiryDays(d)}
                    className={`px-3 py-1.5 rounded-xl border text-xs transition-all
 ${
   expiryDays === d
     ? "bg-vault-accent/10 border-vault-accent/40 text-vault-accent"
     : "bg-vault-surface border-vault-border text-vault-muted hover:text-vault-text"
 }`}
                  >
                    {d === undefined ? t("None") : t("{d}d", { d })}
                  </button>
                ))}
              </div>
            </Field>
          )}
          {/* Notes */}
          <Field label={t("Notes")}>
            <MarkdownNotes value={notes} onChange={setNotes} minRows={3} />
          </Field>
          {/* Tags */}
          <Field label={t("Tags (comma-separated)")}>
            <input
              value={tags}
              onChange={(e) => setTags(e.target.value)}
              placeholder={t("work, personal, crypto...")}
              className={inputCls}
            />
          </Field>
          {/* Favorite */}
          <label className="flex items-center gap-2 cursor-pointer select-none">
            <input
              type="checkbox"
              checked={favorite}
              onChange={(e) => setFavorite(e.target.checked)}
              className="accent-vault-accent w-4 h-4 rounded"
            />
            <span className="text-sm text-vault-text">
              {t("Mark as favorite")}
            </span>
          </label>
          {/* TOTP section */}
          <div className="border border-vault-border rounded-xl overflow-hidden">
            <button
              onClick={() => setShowTotp((v) => !v)}
              className="w-full flex items-center justify-between px-4 py-3 bg-vault-surface
 hover:bg-vault-card/50 transition-colors text-sm"
            >
              <span className="font-medium text-vault-text">
                {t("Two-Factor Auth (TOTP)")}
              </span>
              {showTotp ? (
                <IconChevronUp className="w-4 h-4 text-vault-muted" />
              ) : (
                <IconChevronDown className="w-4 h-4 text-vault-muted" />
              )}
            </button>

            {showTotp && (
              <div className="p-4 border-t border-vault-border space-y-3 bg-vault-bg/50">
                {/* Kind picker */}
                <div className="flex gap-1.5 flex-wrap">
                  {(["totp", "steam", "yandex", "motp"] as TotpKind[]).map(
                    (k) => (
                      <button
                        key={k}
                        onClick={() => setTotpKind(k)}
                        className={`px-3 py-1.5 rounded-xl border text-xs transition-all
 ${
   totpKind === k
     ? "bg-vault-accent/10 border-vault-accent/40 text-vault-accent"
     : "bg-vault-surface border-vault-border text-vault-muted hover:text-vault-text"
 }`}
                      >
                        {k === "totp"
                          ? t("Standard")
                          : k === "steam"
                            ? t("Steam Guard")
                            : k === "yandex"
                              ? t("Yandex")
                              : "mOTP"}
                      </button>
                    ),
                  )}
                </div>

                <div>
                  <label className="text-xs text-vault-muted block mb-1">
                    {totpInput.startsWith("otpauth://")
                      ? "otpauth:// URI"
                      : t("Base32 secret or otpauth:// URI")}
                  </label>
                  <input
                    value={totpInput}
                    onChange={(e) => setTotpInput(e.target.value)}
                    placeholder={
                      totpKind === "steam"
                        ? t("Steam secret (base32)...")
                        : "JBSWY3DPEHPK3PXP or otpauth://..."
                    }
                    className={`${inputCls} font-mono text-xs`}
                  />
                </div>

                {(totpKind === "yandex" || totpKind === "motp") && (
                  <div>
                    <label className="text-xs text-vault-muted block mb-1">
                      {totpKind === "motp"
                        ? t("PIN (required for mOTP)")
                        : t("PIN (required for Yandex)")}
                    </label>
                    <input
                      value={totpPin}
                      onChange={(e) => setTotpPin(e.target.value)}
                      type="password"
                      placeholder={t("PIN...")}
                      className={inputCls}
                    />
                  </div>
                )}

                <p className="text-xs text-vault-muted leading-relaxed">
                  {totpKind === "steam" &&
                    t(
                      "Steam Guard: 5-character codes from Steam's custom alphabet.",
                    )}
                  {totpKind === "yandex" &&
                    t("Yandex OTP: 8-digit codes, SHA-256, PIN-salted key.")}
                  {totpKind === "motp" &&
                    t("mOTP: MD5-based 6-char codes, 10 second period, PIN required.")}
                  {totpKind === "totp" &&
                    t(
                      "Standard RFC 6238 TOTP, works with Google Authenticator, Authy and similar apps.",
                    )}
                </p>
              </div>
            )}
          </div>
          {/* Custom fields section */}
          <div className="border border-vault-border rounded-xl overflow-hidden">
            <button
              onClick={() => setShowCustom((v) => !v)}
              className="w-full flex items-center justify-between px-4 py-3 bg-vault-surface
 hover:bg-vault-card/50 transition-colors text-sm"
            >
              <span className="font-medium text-vault-text">
                {t("Custom Fields")}
                {customFields.length > 0 && (
                  <span className="ms-2 text-xs text-vault-accent">
                    ({customFields.length})
                  </span>
                )}
              </span>
              {showCustom ? (
                <IconChevronUp className="w-4 h-4 text-vault-muted" />
              ) : (
                <IconChevronDown className="w-4 h-4 text-vault-muted" />
              )}
            </button>

            {showCustom && (
              <div className="p-4 border-t border-vault-border space-y-3 bg-vault-bg/50">
                {customFields.map((field, i) => (
                  <div key={i} className="flex gap-2 items-start">
                    <div className="flex-1 space-y-2">
                      <input
                        value={field.label}
                        onChange={(e) =>
                          updateField(i, { label: e.target.value })
                        }
                        placeholder={t("Field name")}
                        className={`${inputCls} text-xs`}
                      />
                      <div className="flex gap-2">
                        <select
                          value={field.kind}
                          onChange={(e) =>
                            updateField(i, { kind: e.target.value as any })
                          }
                          className="bg-vault-surface border border-vault-border text-vault-muted text-xs
 rounded-xl px-3 py-2 focus:outline-none focus:border-vault-accent/60"
                        >
                          <option value="text">{t("Text")}</option>
                          <option value="hidden">{t("Hidden")}</option>
                          <option value="boolean">{t("Boolean")}</option>
                        </select>
                        {field.kind === "boolean" ? (
                          <select
                            value={field.value}
                            onChange={(e) =>
                              updateField(i, { value: e.target.value })
                            }
                            className="flex-1 bg-vault-surface border border-vault-border text-vault-text text-xs
 rounded-xl px-3 py-2 focus:outline-none focus:border-vault-accent/60"
                          >
                            <option value="true">{t("Yes / True")}</option>
                            <option value="false">{t("No / False")}</option>
                          </select>
                        ) : (
                          <input
                            value={field.value}
                            onChange={(e) =>
                              updateField(i, { value: e.target.value })
                            }
                            type={field.kind === "hidden" ? "password" : "text"}
                            placeholder={t("Value...")}
                            className={`flex-1 ${inputCls} text-xs ${field.kind === "hidden" ? "font-mono" : ""}`}
                          />
                        )}
                      </div>
                    </div>
                    <button
                      onClick={() => removeField(i)}
                      className="text-vault-muted hover:text-vault-danger mt-2.5 transition-colors"
                    >
                      <IconX className="w-4 h-4" />
                    </button>
                  </div>
                ))}

                <button
                  onClick={addCustomField}
                  className="w-full flex items-center justify-center gap-2 py-2.5 rounded-xl border
 border-dashed border-vault-border text-vault-muted hover:text-vault-text
 hover:border-vault-accent/40 transition-colors text-xs"
                >
                  <IconPlus className="w-3.5 h-3.5" /> {t("Add custom field")}
                </button>
              </div>
            )}
          </div>
        </div>
      </div>

      {/* Footer */}
      <div className="p-5 border-t border-vault-border bg-vault-surface shrink-0">
        <div className="max-w-lg mx-auto flex gap-3">
          <button
            onClick={onCancel}
            className="flex-1 bg-vault-card border border-vault-border hover:border-vault-accent/30
 text-vault-muted rounded-xl py-3 text-sm transition-colors"
          >
            {t("Cancel")}
          </button>
          <button
            onClick={submit}
            disabled={!canSubmit || loading}
            className="flex-1 bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-40
 text-on-accent rounded-xl py-3 text-sm font-medium transition-all"
          >
            {loading ? t("Saving...") : t("Save Entry")}
          </button>
        </div>
      </div>
    </div>
  );
}

// Tiny helpers

const inputCls = `w-full bg-vault-surface border border-vault-border rounded-xl px-4 py-3
 text-vault-text text-sm placeholder:text-vault-muted
 focus:border-vault-accent/60 focus:outline-none transition-colors`;

function Field({
  label,
  children,
}: {
  label: string;
  children: React.ReactNode;
}) {
  return (
    <div>
      <Label>{label}</Label>
      {children}
    </div>
  );
}

function Label({ children }: { children: React.ReactNode }) {
  return (
    <label className="text-xs text-vault-muted uppercase tracking-widest block mb-2">
      {children}
    </label>
  );
}

function IconBtn({
  onClick,
  disabled,
  title,
  children,
}: {
  onClick: () => void;
  disabled?: boolean;
  title: string;
  children: React.ReactNode;
}) {
  return (
    <button
      onClick={onClick}
      disabled={disabled}
      title={title}
      className="bg-vault-surface border border-vault-border hover:border-vault-accent/40
 text-vault-muted hover:text-vault-accent rounded-xl px-3 transition-colors
 disabled:opacity-40"
    >
      {children}
    </button>
  );
}
