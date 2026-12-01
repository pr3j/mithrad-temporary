// src/components/EntryDetail.tsx
import { useState, useEffect, useCallback } from "react";
import {
  IconAlertCircle,
  IconArrowLeft,
  IconCheck,
  IconClock,
  IconCopy,
  IconEdit3,
  IconEye,
  IconEyeOff,
  IconFolder,
  IconGlobe,
  IconImage,
  IconKey,
  IconPlus,
  IconRefreshCw,
  IconSave,
  IconShieldAlert,
  IconStar,
  IconPin,
  IconTrash2,
  IconX,
} from "../lib/icons";
import type {
  EntrySummary,
  TotpResult,
  CustomFieldInput,
  Tier,
  TotpKind,
} from "../lib/tauri-bridge";
import * as api from "../lib/tauri-bridge";
import { EntryIcon } from "./EntryIcon";
import { pickIconFromDisk } from "../lib/icon-picker";
import { formatDistanceToNow, format } from "date-fns";
import EntryHistoryPanel from "./EntryHistoryPanel";
import AttachmentsPanel from "./AttachmentsPanel";
import MarkdownNotes from "./MarkdownNotes";
import InlinePasswordGenerator from "./InlinePasswordGenerator";
import { useI18n } from "../lib/i18n";
import { faIR as faLocale, de as deLocale } from "date-fns/locale";

interface Props {
  entry: EntrySummary;
  onBack: () => void;
  onDelete: (id: string) => void;
  onToggleFavorite: (id: string) => void;
  onTogglePin: (id: string) => void;
  onPasswordChanged: () => void;
}

export default function EntryDetail({
  entry,
  onBack,
  onDelete,
  onToggleFavorite,
  onTogglePin,
  onPasswordChanged,
}: Props) {
  const { lang, t } = useI18n();
  const [historyVersion, setHistoryVersion] = useState(0);
  const bumpHistory = useCallback(() => setHistoryVersion((v) => v + 1), []);
  const [password, setPassword] = useState<string | null>(null);
  const [showPw, setShowPw] = useState(false);
  const [pwCopied, setPwCopied] = useState(false);
  const [userCopied, setUserCopied] = useState(false);
  const [totpResult, setTotpResult] = useState<TotpResult | null>(null);
  const [totpCopied, setTotpCopied] = useState(false);
  const [confirmDel, setConfirmDel] = useState(false);
  const [alsoProposeDelete, setAlsoProposeDelete] = useState(false);
  const [loading, setLoading] = useState(false);
  const [editPw, setEditPw] = useState(false);
  const [newPw, setNewPw] = useState("");
  const [pwSaved, setPwSaved] = useState(false);
  // Icon state
  const [currentIcon, setCurrentIcon] = useState<string | undefined>(
    entry.icon_url ?? undefined,
  );
  const [iconError, setIconError] = useState<string | null>(null);
  const [iconSaving, setIconSaving] = useState(false);
  // Folder assignment state
  const [folders, setFolders] = useState<api.EntrySummary[]>([]);
  const [movingFolder, setMovingFolder] = useState(false);
  // Notes editing state
  const [editingNotes, setEditingNotes] = useState(false);
  const [notesDraft, setNotesDraft] = useState(entry.notes ?? "");
  const [savingNotes, setSavingNotes] = useState(false);
  // TOTP editing state
  const [editingTotp, setEditingTotp] = useState(false);
  const [totpInput, setTotpInput] = useState("");
  const [totpPin, setTotpPin] = useState("");
  const [totpKind, setTotpKind] = useState<TotpKind>("totp");
  // Sync share state
  const [showSyncShare, setShowSyncShare] = useState(false);
  const [syncAddress, setSyncAddress] = useState("");
  const [syncBusy, setSyncBusy] = useState(false);
  const [syncResult, setSyncResult] = useState<string | null>(null);
  const [syncMode, setSyncMode] = useState<"create" | "update">("create");
  const [savingTotp, setSavingTotp] = useState(false);
  // Tier move state
  const [showTierMenu, setShowTierMenu] = useState(false);
  const [movingTier, setMovingTier] = useState(false);
  // Custom fields editing state
  const [editingCustomFields, setEditingCustomFields] = useState(false);
  const [customFields, setCustomFields] = useState<api.CustomFieldView[] | null>(
    null,
  );
  const [customFieldsDraft, setCustomFieldsDraft] = useState<
    CustomFieldInput[]
  >([]);
  const [savingFields, setSavingFields] = useState(false);
  const [revealedFields, setRevealedFields] = useState<Set<string>>(new Set());
  const [copiedField, setCopiedField] = useState<string | null>(null);
  const [showCardSecrets, setShowCardSecrets] = useState(false);
  // Title / username / URL editing state (entry identity can be renamed any time)
  const [editingTitle, setEditingTitle] = useState(false);
  const [titleDraft, setTitleDraft] = useState(entry.title);
  const [editingUsername, setEditingUsername] = useState(false);
  const [usernameDraft, setUsernameDraft] = useState(entry.username);
  const [editingUrl, setEditingUrl] = useState(false);
  const [urlDraft, setUrlDraft] = useState(entry.url ?? "");
  const [savingIdentity, setSavingIdentity] = useState(false);

  // TOTP auto-refresh
  useEffect(() => {
    if (!entry.has_totp) return;
    const refresh = async () => {
      try {
        setTotpResult(await api.getTotp(entry.id));
      } catch {}
    };
    refresh();
    const interval = setInterval(refresh, 1000);
    return () => clearInterval(interval);
  }, [entry.id, entry.has_totp]);

  // Load sibling folder entries so the user can move this entry between folders
  useEffect(() => {
    api
      .listEntries(entry.tier)
      .then((all) => setFolders(all.filter((e) => e.entry_kind === "folder")))
      .catch(() => {});
  }, [entry.id, entry.tier]);

  const loadCustomFields = useCallback(async () => {
    try {
      setCustomFields(await api.getCustomFields(entry.id));
    } catch {
      setCustomFields([]);
    }
  }, [entry.id]);

  useEffect(() => {
    loadCustomFields();
  }, [loadCustomFields]);

  const beginEditCustomFields = async () => {
    let fields = customFields;
    if (!fields) {
      try {
        fields = await api.getCustomFields(entry.id);
        setCustomFields(fields);
      } catch {
        fields = [];
      }
    }
    setCustomFieldsDraft(
      (fields ?? []).map((f) => ({
        label: f.label,
        kind: f.kind,
        value: f.value,
      })),
    );
    setEditingCustomFields(true);
  };

  const toggleFieldReveal = (id: string) =>
    setRevealedFields((prev) => {
      const next = new Set(prev);
      next.has(id) ? next.delete(id) : next.add(id);
      return next;
    });

  const copyFieldValue = async (field: api.CustomFieldView) => {
    if (!field.value) return;
    const text =
      field.kind === "boolean"
        ? field.value === "true"
          ? t("Yes")
          : t("No")
        : field.value;
    try {
      await api.copyText(text);
      setCopiedField(field.id);
      setTimeout(
        () => setCopiedField((cur) => (cur === field.id ? null : cur)),
        1500,
      );
    } catch {}
  };

  const removeCustomField = async (field: api.CustomFieldView) => {
    if (!customFields) return;
    if (!window.confirm(t('Delete the "{label}" field?', { label: field.label })))
      return;
    try {
      const remaining = customFields.filter((f) => f.id !== field.id);
      await api.updateEntry({
        entryId: entry.id,
        customFields: remaining.map((f) => ({
          label: f.label,
          kind: f.kind,
          value: f.value,
        })),
      });
      setCustomFields(remaining);
      bumpHistory();
      onPasswordChanged();
    } catch {}
  };

  const moveToFolder = useCallback(
    async (newFolderId: string | undefined) => {
      setMovingFolder(true);
      try {
        await api.updateEntry({
          entryId: entry.id,
          folderId: newFolderId,
          clearFolder: newFolderId === undefined,
        });
        bumpHistory();
        onPasswordChanged();
      } catch {}
      setMovingFolder(false);
    },
    [entry.id, onPasswordChanged, bumpHistory],
  );

  const saveNotes = useCallback(async () => {
    setSavingNotes(true);
    try {
      const trimmed = notesDraft.trim();
      await api.updateEntry({
        entryId: entry.id,
        notes: trimmed || undefined,
        clearNotes: trimmed === "",
      });
      setEditingNotes(false);
      bumpHistory();
      onPasswordChanged(); // generic "refresh entries + selected entry" callback
    } catch {}
    setSavingNotes(false);
  }, [entry.id, notesDraft, onPasswordChanged, bumpHistory]);

  const revealPassword = async () => {
    if (password !== null) {
      setShowPw((v) => !v);
      return;
    }
    setLoading(true);
    try {
      const pw = await api.getPassword(entry.id);
      setPassword(pw);
      setShowPw(true);
    } catch {}
    setLoading(false);
  };

  const copyPassword = async () => {
    await api.copyPassword(entry.id);
    setPwCopied(true);
    setTimeout(() => setPwCopied(false), 2000);
  };

  const copyUsername = async () => {
    await api.copyUsername(entry.id);
    setUserCopied(true);
    setTimeout(() => setUserCopied(false), 1500);
  };

  const copyTotp = async () => {
    if (!totpResult) return;
    try {
      await api.copyTotp(entry.id);
      setTotpCopied(true);
      setTimeout(() => setTotpCopied(false), 1500);
    } catch {}
  };

  const saveNewPassword = async () => {
    if (!newPw || newPw.length < 1) return;
    setLoading(true);
    try {
      await api.setPassword(entry.id, newPw);
      setPassword(newPw);
      setEditPw(false);
      setNewPw("");
      setPwSaved(true);
      bumpHistory();
      onPasswordChanged();
      setTimeout(() => setPwSaved(false), 2000);
    } catch {}
    setLoading(false);
  };

  const saveTitle = async () => {
    const trimmed = titleDraft.trim();
    if (!trimmed) return;
    setSavingIdentity(true);
    try {
      await api.updateEntry({ entryId: entry.id, title: trimmed });
      setEditingTitle(false);
      bumpHistory();
      onPasswordChanged();
    } catch {
    } finally {
      setSavingIdentity(false);
    }
  };

  const saveUsername = async () => {
    setSavingIdentity(true);
    try {
      await api.updateEntry({
        entryId: entry.id,
        username: usernameDraft.trim(),
      });
      setEditingUsername(false);
      bumpHistory();
      onPasswordChanged();
    } catch {
    } finally {
      setSavingIdentity(false);
    }
  };

  const saveUrl = async () => {
    setSavingIdentity(true);
    try {
      await api.updateEntry({ entryId: entry.id, url: urlDraft.trim() });
      setEditingUrl(false);
      bumpHistory();
      onPasswordChanged();
    } catch {
    } finally {
      setSavingIdentity(false);
    }
  };

  const pickIcon = useCallback(async () => {
    setIconError(null);
    try {
      const result = await pickIconFromDisk();
      if (!result) return;
      setIconSaving(true);
      await api.setIcon(entry.id, result.dataUri);
      setCurrentIcon(result.dataUri);
      bumpHistory();
    } catch (e: any) {
      setIconError(String(e));
    } finally {
      setIconSaving(false);
    }
  }, [entry.id, bumpHistory]);

  const removeIcon = useCallback(async () => {
    setIconSaving(true);
    try {
      await api.setIcon(entry.id, null);
      setCurrentIcon(undefined);
      bumpHistory();
    } catch {}
    setIconSaving(false);
  }, [entry.id, bumpHistory]);

  const shareViaSync = async () => {
    setSyncBusy(true);
    setSyncResult(null);
    try {
      // The app has no record of which paired devices already have this
      // entry, syncMode is the user's own explicit statement of that,
      // not something inferred. Create and Update use the same "safe
      // subset" wire shape (see sync/apply.rs's SyncEntryPayload); the
      // only difference the admin/receiving side sees is which
      // operation it's approving.
      if (syncMode === "update") {
        await api.syncProposeUpdate(entry.id, syncAddress.trim() || undefined);
      } else {
        await api.syncProposeCreate(entry.id, syncAddress.trim() || undefined);
      }
      setSyncResult(t("Sent, waiting on the admin device to approve it."));
    } catch (e: any) {
      setSyncResult(String(e));
    }
    setSyncBusy(false);
  };

  const tierColor = {
    low: "text-vault-low",
    mid: "text-vault-mid",
    high: "text-vault-high",
  }[entry.tier];
  const tierDot = {
    low: "bg-vault-low",
    mid: "bg-vault-mid",
    high: "bg-vault-high",
  }[entry.tier];
  const tierName = {
    low: "Low",
    mid: "Mid",
    high: "High",
  }[entry.tier];
  const updated = formatDistanceToNow(new Date(entry.updated_at * 1000), {
    addSuffix: true,
    locale: lang === "fa" ? faLocale : lang === "de" ? deLocale : undefined,
  });
  const isExpired =
    entry.days_until_expiry !== null && entry.days_until_expiry < 0;
  const expiringSoon =
    entry.days_until_expiry !== null &&
    entry.days_until_expiry >= 0 &&
    entry.days_until_expiry <= 7;

  // TOTP progress: use entry.totp_config period or fall back
  const totpPeriod = totpResult?.period ?? 30;
  const totpPct = totpResult ? totpResult.remaining / totpPeriod : 0;

  const customFieldCount = customFields?.length ?? entry.custom_field_count;

  const fieldValue = (...labels: string[]) => {
    if (!customFields) return "";
    const wanted = labels.map((l) => l.toLowerCase());
    const exact = customFields.find((f) =>
      wanted.includes(f.label.trim().toLowerCase()),
    );
    const loose = customFields.find((f) =>
      wanted.some((l) => f.label.toLowerCase().includes(l)),
    );
    return (exact ?? loose)?.value ?? "";
  };

  const cardNumber = fieldValue("card number", "card no", "number");
  const cardExpiry = fieldValue("expiry date", "expiry", "expires");
  const cardIssuer = fieldValue("bank / issuer", "bank", "issuer");
  const idDob = fieldValue("date of birth", "dob", "birth");
  const idNumber = fieldValue(
    "national id",
    "passport number",
    "driver license",
    "id number",
  );
  const idAddress = fieldValue("address");

  return (
    <div className="h-screen bg-vault-bg flex flex-col">
      <header className="min-h-14 border-b border-vault-border flex items-center gap-2 sm:gap-3 px-3 sm:px-5 bg-vault-surface shrink-0">
        <button
          onClick={onBack}
          className="text-vault-muted hover:text-vault-text transition-colors"
        >
          <IconArrowLeft className="w-5 h-5 rtl:rotate-180" />
        </button>

        {/* Icon with picker on click */}
        <div className="relative shrink-0 group">
          <EntryIcon title={entry.title} iconUrl={currentIcon} size="sm" />
          {/* Hover overlay shows pick/remove options */}
          <div
            className="absolute inset-0 rounded-xl bg-black/60 opacity-0 group-hover:opacity-100
 transition-opacity flex items-center justify-center gap-1"
          >
            <button
              onClick={pickIcon}
              disabled={iconSaving}
              title={t("Pick icon from disk")}
              className="text-white hover:text-vault-accent p-0.5 transition-colors"
            >
              <IconImage className="w-3 h-3" />
            </button>
            {currentIcon && (
              <button
                onClick={removeIcon}
                disabled={iconSaving}
                title={t("Remove icon")}
                className="text-white hover:text-vault-danger p-0.5 transition-colors"
              >
                <IconX className="w-3 h-3" />
              </button>
            )}
          </div>
        </div>

        <div className="flex items-center gap-2 flex-1 min-w-0">
          <span className={`w-2 h-2 rounded-full ${tierDot} shrink-0`} />
          <h1 className="text-sm font-semibold text-vault-text truncate">
            {entry.title}
          </h1>
        </div>
        <div className="flex items-center gap-2 shrink-0">
          <button
            onClick={() => onToggleFavorite(entry.id)}
            className={`text-vault-muted hover:text-vault-warn transition-colors ${entry.favorite ? "text-vault-warn" : ""}`}
          >
            <IconStar
              className={`w-4 h-4 ${entry.favorite ? "fill-vault-warn" : ""}`}
            />
          </button>
          <button
            onClick={() => onTogglePin(entry.id)}
            title={entry.pinned ? t("Unpin") : t("Pin to top")}
            aria-label={entry.pinned ? t("Unpin") : t("Pin to top")}
            aria-pressed={entry.pinned}
            className={`transition-colors ${
              entry.pinned
                ? "text-vault-accent"
                : "text-vault-muted hover:text-vault-text"
            }`}
          >
            <IconPin className="w-4 h-4" />
          </button>
          <div className="relative">
            <div className="flex items-center gap-1">
              <span
                className={`text-xs ${tierColor} bg-vault-card border border-vault-border rounded-lg px-2 py-1`}
              >
                {t(tierName)}
              </span>
              <button
                onClick={() => setShowTierMenu((v) => !v)}
                disabled={movingTier}
                className="text-vault-muted hover:text-vault-accent transition-colors p-0.5"
                title={t("Move to another tier")}
              >
                <IconEdit3 className="w-3 h-3" />
              </button>
            </div>
            {showTierMenu && (
              <div
                className="absolute top-full end-0 mt-1 bg-vault-surface border border-vault-border
 rounded-xl shadow-xl z-50 py-1 min-w-[120px] fade-in"
                onMouseLeave={() => setShowTierMenu(false)}
              >
                {(["low", "mid", "high"] as Tier[])
                  .filter((tier) => tier !== entry.tier)
                  .map((tier) => (
                    <button
                      key={tier}
                      onClick={async () => {
                        setMovingTier(true);
                        try {
                          await api.moveEntryTier(entry.id, tier);
                          onBack();
                        } catch {}
                        setMovingTier(false);
                        setShowTierMenu(false);
                      }}
                      className="w-full flex items-center gap-2 px-3 py-2 text-xs text-vault-text
 hover:bg-vault-card/60 transition-colors"
                    >
                      <span
                        className={`w-2 h-2 rounded-full ${tier === "low" ? "bg-vault-low" : tier === "mid" ? "bg-vault-mid" : "bg-vault-high"}`}
                      />
                      {t("Move to {tier}", {
                        tier: t(
                          tier === "low"
                            ? "Low"
                            : tier === "mid"
                              ? "Mid"
                              : "High",
                        ),
                      })}
                    </button>
                  ))}
              </div>
            )}
          </div>
        </div>
      </header>

      <div className="flex-1 overflow-y-auto p-3 sm:p-5">
        <div className="max-w-lg mx-auto space-y-3">
          {/* Graphical identity: a real-looking card at the very top */}
          {entry.entry_kind === "credit_card" && (
            <CreditCardVisual
              holder={entry.username}
              number={cardNumber}
              expiry={cardExpiry}
              issuer={cardIssuer}
              revealed={showCardSecrets}
              onToggleReveal={() => setShowCardSecrets((v) => !v)}
            />
          )}
          {entry.entry_kind === "identity" && (
            <IdentityCardVisual
              fullName={entry.username}
              dob={idDob}
              idNumber={idNumber}
              address={idAddress}
              revealed={showCardSecrets}
              onToggleReveal={() => setShowCardSecrets((v) => !v)}
            />
          )}

          {/* Icon error */}
          {iconError && (
            <div
              className="flex items-center gap-2 px-4 py-3 rounded-xl border border-vault-danger/30
 bg-vault-danger/5 text-vault-danger text-xs fade-in"
            >
              <IconAlertCircle className="w-4 h-4 shrink-0" />
              {iconError}
              <button
                onClick={() => setIconError(null)}
                className="ms-auto underline"
              >
                {t("Dismiss")}
              </button>
            </div>
          )}

          {/* Expiry warning */}
          {(isExpired || expiringSoon) && (
            <div
              className={`flex items-center gap-2 px-4 py-3 rounded-xl border text-xs fade-in
 ${
   isExpired
     ? "bg-vault-danger/5 border-vault-danger/30 text-vault-danger"
     : "bg-vault-warn/5 border-vault-warn/30 text-vault-warn"
 }`}
            >
              <IconAlertCircle className="w-4 h-4 shrink-0" />
              {isExpired
                ? t("Password expired {days} days ago", {
                    days: Math.abs(entry.days_until_expiry!),
                  })
                : t("Password expires in {days} days", {
                    days: entry.days_until_expiry ?? 0,
                  })}
            </div>
          )}

          {/* Title (entry name, editable) */}
          <InfoCard
            label={t("Entry name")}
            actions={
              !editingTitle ? (
                <ActionBtn
                  onClick={() => {
                    setTitleDraft(entry.title);
                    setEditingTitle(true);
                  }}
                  title={t("Rename entry")}
                >
                  <IconEdit3 className="w-3.5 h-3.5" />
                </ActionBtn>
              ) : undefined
            }
          >
            {editingTitle ? (
              <div className="space-y-2">
                <input
                  value={titleDraft}
                  onChange={(e) => setTitleDraft(e.target.value)}
                  placeholder={t("Entry name")}
                  className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2 text-sm text-vault-text placeholder:text-vault-muted focus:border-vault-accent/60 focus:outline-none"
                />
                <div className="flex gap-2">
                  <button
                    onClick={() => setEditingTitle(false)}
                    className="flex-1 bg-vault-card border border-vault-border rounded-xl py-2 text-xs text-vault-muted"
                  >
                    {t("Cancel")}
                  </button>
                  <button
                    onClick={saveTitle}
                    disabled={!titleDraft.trim() || savingIdentity}
                    className="flex-1 bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-40 rounded-xl py-2 text-xs text-on-accent font-medium"
                  >
                    {savingIdentity ? t("Saving...") : t("Save name")}
                  </button>
                </div>
              </div>
            ) : (
              <span className="text-vault-text text-sm font-medium break-words">
                {entry.title}
              </span>
            )}
          </InfoCard>

          {/* Username (editable) */}
          <InfoCard
            label={t("Username")}
            actions={
              <div className="flex gap-2">
                <ActionBtn
                  onClick={copyUsername}
                  title={t("Copy username")}
                >
                  {userCopied ? (
                    <IconCheck className="w-3.5 h-3.5 text-vault-ok" />
                  ) : (
                    <IconCopy className="w-3.5 h-3.5" />
                  )}
                </ActionBtn>
                {!editingUsername && (
                  <ActionBtn
                    onClick={() => {
                      setUsernameDraft(entry.username);
                      setEditingUsername(true);
                    }}
                    title={t("Edit username")}
                  >
                    <IconEdit3 className="w-3.5 h-3.5" />
                  </ActionBtn>
                )}
              </div>
            }
          >
            {editingUsername ? (
              <div className="space-y-2">
                <input
                  value={usernameDraft}
                  onChange={(e) => setUsernameDraft(e.target.value)}
                  placeholder={t("Username or email")}
                  className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2 font-mono text-sm text-vault-text placeholder:text-vault-muted focus:border-vault-accent/60 focus:outline-none"
                />
                <div className="flex gap-2">
                  <button
                    onClick={() => setEditingUsername(false)}
                    className="flex-1 bg-vault-card border border-vault-border rounded-xl py-2 text-xs text-vault-muted"
                  >
                    {t("Cancel")}
                  </button>
                  <button
                    onClick={saveUsername}
                    disabled={savingIdentity}
                    className="flex-1 bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-40 rounded-xl py-2 text-xs text-on-accent font-medium"
                  >
                    {savingIdentity ? t("Saving...") : t("Save username")}
                  </button>
                </div>
              </div>
            ) : (
              <span className="font-mono text-vault-text text-sm break-all">
                {entry.username || t("(empty)")}
              </span>
            )}
          </InfoCard>

          {/* Password */}
          <InfoCard
            label={t("Password")}
            actions={
              <div className="flex gap-2">
                <ActionBtn
                  onClick={revealPassword}
                  title={showPw ? t("Hide") : t("Reveal")}
                >
                  {loading ? (
                    <span className="w-3 h-3 border border-vault-muted border-t-vault-accent rounded-full animate-spin block" />
                  ) : showPw ? (
                    <IconEyeOff className="w-3.5 h-3.5" />
                  ) : (
                    <IconEye className="w-3.5 h-3.5" />
                  )}
                </ActionBtn>
                <ActionBtn
                  onClick={copyPassword}
                  title={t("Copy (auto clears in 10s)")}
                >
                  {pwCopied ? (
                    <IconCheck className="w-3.5 h-3.5 text-vault-ok" />
                  ) : (
                    <IconCopy className="w-3.5 h-3.5" />
                  )}
                </ActionBtn>
                <ActionBtn
                  onClick={() => setEditPw((v) => !v)}
                  title={t("Change password")}
                >
                  <IconEdit3 className="w-3.5 h-3.5" />
                </ActionBtn>
              </div>
            }
          >
            {editPw ? (
              <div className="space-y-2 mt-1">
                <input
                  value={newPw}
                  onChange={(e) => setNewPw(e.target.value)}
                  type="text"
                  placeholder={t("New password")}
                  className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2
 font-mono text-sm text-vault-text placeholder:text-vault-muted
 focus:border-vault-accent/60 focus:outline-none"
                />
                <InlinePasswordGenerator onUse={setNewPw} />
                <div className="flex gap-2">
                  <button
                    onClick={() => setEditPw(false)}
                    className="flex-1 bg-vault-card border border-vault-border rounded-xl py-2 text-xs text-vault-muted"
                  >
                    {t("Cancel")}
                  </button>
                  <button
                    onClick={saveNewPassword}
                    disabled={!newPw || loading}
                    className="flex-1 bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-40
 rounded-xl py-2 text-xs text-on-accent font-medium"
                  >
                    {pwSaved ? t("Saved!") : t("Save")}
                  </button>
                </div>
              </div>
            ) : (
              <div className="flex items-start gap-3">
                <span className="font-mono text-vault-text text-sm flex-1 min-w-0 break-all">
                  {showPw && password ? password : "••••••••••••"}
                </span>
                {entry.password_age_days > 0 && (
                  <span
                    className={`text-xs ${entry.password_age_days > 180 ? "text-vault-warn" : "text-vault-muted"}`}
                  >
                    {t("{days}d old", { days: entry.password_age_days })}
                  </span>
                )}
              </div>
            )}
          </InfoCard>

          {/* URL (editable, add if missing) */}
          <InfoCard
            label={t("URL")}
            actions={
              !editingUrl ? (
                <ActionBtn
                  onClick={() => {
                    setUrlDraft(entry.url ?? "");
                    setEditingUrl(true);
                  }}
                  title={t("Edit URL")}
                >
                  <IconEdit3 className="w-3.5 h-3.5" />
                </ActionBtn>
              ) : undefined
            }
          >
            {editingUrl ? (
              <div className="space-y-2">
                <input
                  value={urlDraft}
                  onChange={(e) => setUrlDraft(e.target.value)}
                  placeholder="https://example.com"
                  className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2 font-mono text-sm text-vault-text placeholder:text-vault-muted focus:border-vault-accent/60 focus:outline-none"
                />
                <div className="flex gap-2">
                  <button
                    onClick={() => setEditingUrl(false)}
                    className="flex-1 bg-vault-card border border-vault-border rounded-xl py-2 text-xs text-vault-muted"
                  >
                    {t("Cancel")}
                  </button>
                  <button
                    onClick={saveUrl}
                    disabled={savingIdentity}
                    className="flex-1 bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-40 rounded-xl py-2 text-xs text-on-accent font-medium"
                  >
                    {savingIdentity ? t("Saving...") : t("Save URL")}
                  </button>
                </div>
              </div>
            ) : entry.url ? (
              <button
                onClick={() => api.openUrl(entry.url).catch(() => {})}
                className="text-vault-accent text-sm font-mono hover:underline flex items-start gap-1 text-start w-full min-w-0"
              >
                <IconGlobe className="w-3.5 h-3.5 shrink-0 mt-0.5" />
                <span className="break-all min-w-0">{entry.url}</span>
              </button>
            ) : (
              <span className="text-sm text-vault-muted">
                {t("(no URL set, click edit to add one)")}
              </span>
            )}
          </InfoCard>

          {/* TOTP */}
          {entry.has_totp && totpResult && !editingTotp && (
            <InfoCard
              label={t("Two-Factor Code")}
              actions={
                <div className="flex gap-2">
                  <ActionBtn onClick={copyTotp} title={t("Copy code")}>
                    {totpCopied ? (
                      <IconCheck className="w-3.5 h-3.5 text-vault-ok" />
                    ) : (
                      <IconCopy className="w-3.5 h-3.5" />
                    )}
                  </ActionBtn>
                  <ActionBtn
                    onClick={() => setEditingTotp(true)}
                    title={t("Edit TOTP")}
                  >
                    <IconEdit3 className="w-3.5 h-3.5" />
                  </ActionBtn>
                </div>
              }
            >
              <div className="flex items-center gap-4">
                <span className="font-mono text-2xl font-medium text-vault-ok tracking-widest">
                  {totpResult.code}
                </span>
                <div className="relative w-9 h-9">
                  <svg className="w-9 h-9 -rotate-90" viewBox="0 0 36 36">
                    <circle
                      cx="18"
                      cy="18"
                      r="15"
                      fill="none"
                      stroke="#2a2a3a"
                      strokeWidth="3"
                    />
                    <circle
                      cx="18"
                      cy="18"
                      r="15"
                      fill="none"
                      stroke={totpPct > 0.33 ? "#00c896" : "#ff8800"}
                      strokeWidth="3"
                      strokeDasharray={`${2 * Math.PI * 15}`}
                      strokeDashoffset={`${2 * Math.PI * 15 * (1 - totpPct)}`}
                      className="transition-all duration-1000"
                    />
                  </svg>
                  <span
                    className="absolute inset-0 flex items-center justify-center text-xs font-mono"
                    style={{ color: totpPct > 0.33 ? "#00c896" : "#ff8800" }}
                  >
                    {totpResult.remaining}
                  </span>
                </div>
              </div>
            </InfoCard>
          )}

          {/* TOTP Editor */}
          {editingTotp && (
            <div className="bg-vault-surface border border-vault-border rounded-xl overflow-hidden fade-in">
              <p className="text-xs text-vault-muted uppercase tracking-widest px-4 pt-4 pb-2">
                {t("Configure Two-Factor Auth")}
              </p>
              <div className="p-4 pt-2 space-y-3">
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
                    className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2
 font-mono text-xs text-vault-text placeholder:text-vault-muted
 focus:border-vault-accent/60 focus:outline-none"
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
                      className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2
 text-xs text-vault-text placeholder:text-vault-muted
 focus:border-vault-accent/60 focus:outline-none"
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
                <div className="flex gap-2 pt-1">
                  <button
                    onClick={() => {
                      setEditingTotp(false);
                      setTotpInput("");
                      setTotpPin("");
                      setTotpKind("totp");
                    }}
                    className="flex-1 bg-vault-card border border-vault-border rounded-xl py-2 text-xs text-vault-muted"
                  >
                    {t("Cancel")}
                  </button>
                  <button
                    onClick={async () => {
                      setSavingTotp(true);
                      try {
                        await api.updateEntry({
                          entryId: entry.id,
                          totpInput: totpInput || undefined,
                          totpPin:
                            totpKind === "yandex" || totpKind === "motp"
                              ? totpPin
                              : undefined,
                          totpKind: totpInput ? totpKind : undefined,
                        });
                        setEditingTotp(false);
                        setTotpInput("");
                        setTotpPin("");
                        setTotpKind("totp");
                        bumpHistory();
                        onPasswordChanged();
                      } catch {}
                      setSavingTotp(false);
                    }}
                    disabled={(!totpInput && entry.has_totp) || savingTotp}
                    className="flex-1 bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-40
 rounded-xl py-2 text-xs text-on-accent font-medium"
                  >
                    {t("Save")}
                  </button>
                  {entry.has_totp && (
                    <button
                      onClick={async () => {
                        setSavingTotp(true);
                        try {
                          await api.updateEntry({
                            entryId: entry.id,
                            clearTotp: true,
                          });
                          setEditingTotp(false);
                          setTotpKind("totp");
                          bumpHistory();
                          onPasswordChanged();
                        } catch {}
                        setSavingTotp(false);
                      }}
                      disabled={savingTotp}
                      className="bg-vault-danger/20 border border-vault-danger/40 hover:bg-vault-danger/30
 rounded-xl py-2 text-xs text-vault-danger font-medium px-4"
                    >
                      {t("Remove")}
                    </button>
                  )}
                </div>
              </div>
            </div>
          )}

          {/* TOTP setup affordance when entry has no TOTP yet */}
          {!entry.has_totp && !editingTotp && (
            <button
              onClick={() => setEditingTotp(true)}
              className="flex items-center gap-2 text-vault-muted hover:text-vault-text text-sm transition-colors"
            >
              <IconPlus className="w-3.5 h-3.5" /> {t("Add two-factor auth")}
            </button>
          )}

          {/* Notes, markdown preview with inline edit */}
          {(entry.notes || editingNotes) && (
            <InfoCard
              label={t("Notes")}
              actions={
                !editingNotes ? (
                  <button
                    onClick={() => {
                      setNotesDraft(entry.notes ?? "");
                      setEditingNotes(true);
                    }}
                    className="text-vault-muted hover:text-vault-text transition-colors"
                  >
                    <IconEdit3 className="w-3.5 h-3.5" />
                  </button>
                ) : undefined
              }
            >
              {editingNotes ? (
                <div className="space-y-2">
                  <MarkdownNotes
                    value={notesDraft}
                    onChange={setNotesDraft}
                    minRows={4}
                  />
                  <div className="flex gap-2">
                    <button
                      onClick={() => {
                        setEditingNotes(false);
                        setNotesDraft(entry.notes ?? "");
                      }}
                      className="flex-1 bg-vault-surface border border-vault-border rounded-xl py-2 text-xs text-vault-muted"
                    >
                      {t("Cancel")}
                    </button>
                    <button
                      onClick={saveNotes}
                      disabled={savingNotes}
                      className="flex-1 bg-vault-accent/10 border border-vault-accent/30 hover:bg-vault-accent/20
 rounded-xl py-2 text-xs text-vault-accent font-medium disabled:opacity-50"
                    >
                      {savingNotes ? t("Saving...") : t("Save Notes")}
                    </button>
                  </div>
                </div>
              ) : (
                <MarkdownNotes
                  value={entry.notes ?? ""}
                  onChange={() => {}}
                  readOnly
                />
              )}
            </InfoCard>
          )}

          {/* "Add notes" affordance when there are none yet */}
          {!entry.notes && !editingNotes && (
            <button
              onClick={() => {
                setNotesDraft("");
                setEditingNotes(true);
              }}
              className="flex items-center gap-2 text-vault-muted hover:text-vault-text text-sm transition-colors"
            >
              <IconEdit3 className="w-3.5 h-3.5" /> {t("Add notes")}
            </button>
          )}

          {/* Tags */}
          {entry.tags && entry.tags.length > 0 && (
            <div className="flex flex-wrap gap-1.5 px-1">
              {entry.tags.map((tag) => (
                <span
                  key={tag}
                  className="text-xs bg-vault-card border border-vault-border text-vault-muted
 rounded-lg px-2.5 py-1 break-all max-w-full"
                >
                  {tag}
                </span>
              ))}
            </div>
          )}

          {/* Metadata */}
          <div className="flex items-center gap-4 text-xs text-vault-muted px-1">
            <span className="flex items-center gap-1">
              <IconClock className="w-3 h-3" /> {t("Updated {when}", { when: updated })}
            </span>
            {customFieldCount > 0 && (
              <span className="flex items-center gap-1">
                <IconKey className="w-3 h-3" />{" "}
                {t("{count} custom fields", { count: customFieldCount })}
              </span>
            )}
          </div>

          {/* Custom fields: preview when idle, inline editor when editing */}
          <div className="border-t border-vault-border pt-4">
            <div className="flex items-center justify-between mb-2">
              <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest flex items-center gap-2">
                <IconKey className="w-3.5 h-3.5" /> {t("Custom Fields")}
                {customFieldCount > 0 && (
                  <span className="text-vault-accent normal-case tracking-normal">
                    ({customFieldCount})
                  </span>
                )}
              </p>
              {!editingCustomFields && (
                <button
                  onClick={beginEditCustomFields}
                  className="text-xs text-vault-accent hover:underline flex items-center gap-1"
                >
                  <IconEdit3 className="w-3 h-3" />{" "}
                  {customFieldCount > 0 ? t("Edit") : t("Add")}
                </button>
              )}
            </div>
            {editingCustomFields ? (
              <div className="space-y-2 fade-in">
                {customFieldsDraft.map((f, i) => (
                  <div key={i} className="flex items-center gap-2">
                    <input
                      value={f.label}
                      onChange={(e) => {
                        const next = [...customFieldsDraft];
                        next[i] = { ...next[i], label: e.target.value };
                        setCustomFieldsDraft(next);
                      }}
                      placeholder={t("Label")}
                      className="flex-1 min-w-0 bg-vault-card border border-vault-border rounded-xl px-3 py-2
 text-xs text-vault-text placeholder:text-vault-muted
 focus:border-vault-accent/60 focus:outline-none"
                    />
                    <select
                      value={f.kind}
                      onChange={(e) => {
                        const next = [...customFieldsDraft];
                        next[i] = { ...next[i], kind: e.target.value as any };
                        setCustomFieldsDraft(next);
                      }}
                      className="bg-vault-card border border-vault-border text-vault-muted text-xs
 rounded-xl px-2 py-2 focus:outline-none shrink-0"
                    >
                      <option value="text">{t("Text")}</option>
                      <option value="hidden">{t("Hidden")}</option>
                      <option value="boolean">{t("Boolean")}</option>
                    </select>
                    {f.kind === "boolean" ? (
                      <select
                        value={f.value}
                        onChange={(e) => {
                          const next = [...customFieldsDraft];
                          next[i] = { ...next[i], value: e.target.value };
                          setCustomFieldsDraft(next);
                        }}
                        className="bg-vault-card border border-vault-border text-vault-muted text-xs
 rounded-xl px-2 py-2 focus:outline-none shrink-0"
                      >
                        <option value="true">{t("True")}</option>
                        <option value="false">{t("False")}</option>
                      </select>
                    ) : (
                      <input
                        value={f.value}
                        onChange={(e) => {
                          const next = [...customFieldsDraft];
                          next[i] = { ...next[i], value: e.target.value };
                          setCustomFieldsDraft(next);
                        }}
                        placeholder={t("Value")}
                        type={f.kind === "hidden" ? "password" : "text"}
                        className="flex-1 min-w-0 bg-vault-card border border-vault-border rounded-xl px-3 py-2
 text-xs font-mono text-vault-text placeholder:text-vault-muted
 focus:border-vault-accent/60 focus:outline-none"
                      />
                    )}
                    <button
                      onClick={() =>
                        setCustomFieldsDraft(
                          customFieldsDraft.filter((_, j) => j !== i),
                        )
                      }
                      className="text-vault-muted hover:text-vault-danger transition-colors shrink-0 p-1"
                    >
                      <IconX className="w-3.5 h-3.5" />
                    </button>
                  </div>
                ))}
                <button
                  onClick={() =>
                    setCustomFieldsDraft([
                      ...customFieldsDraft,
                      { label: "", kind: "text", value: "" },
                    ])
                  }
                  className="flex items-center gap-1.5 text-xs text-vault-muted hover:text-vault-accent transition-colors"
                >
                  <IconPlus className="w-3 h-3" /> {t("Add field")}
                </button>
                <div className="flex gap-2 pt-1">
                  <button
                    onClick={() => setEditingCustomFields(false)}
                    className="flex-1 bg-vault-card border border-vault-border rounded-xl py-2 text-xs text-vault-muted"
                  >
                    {t("Cancel")}
                  </button>
                  <button
                    onClick={async () => {
                      setSavingFields(true);
                      try {
                        await api.updateEntry({
                          entryId: entry.id,
                          customFields: customFieldsDraft.filter((f) =>
                            f.label.trim(),
                          ),
                        });
                        setEditingCustomFields(false);
                        await loadCustomFields();
                        bumpHistory();
                        onPasswordChanged();
                      } catch {}
                      setSavingFields(false);
                    }}
                    disabled={savingFields}
                    className="flex-1 bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-40
 rounded-xl py-2 text-xs text-on-accent font-medium"
                  >
                    {savingFields ? t("Saving...") : t("Save Fields")}
                  </button>
                </div>
              </div>
            ) : customFields === null ? (
              <p className="text-xs text-vault-muted px-1">{t("Loading...")}</p>
            ) : customFields.length > 0 ? (
              <div className="space-y-2">
                {customFields.map((f) => {
                  const hidden = f.kind === "hidden";
                  const revealed = revealedFields.has(f.id);
                  const display =
                    f.kind === "boolean"
                      ? f.value === "true"
                        ? t("Yes")
                        : t("No")
                      : hidden && !revealed
                        ? "••••••••"
                        : f.value || t("Not set");
                  return (
                    <div
                      key={f.id}
                      className="bg-vault-surface border border-vault-border rounded-xl px-3 py-2.5"
                    >
                      <div className="flex items-center justify-between gap-2">
                        <span className="text-[11px] uppercase tracking-widest text-vault-muted break-all">
                          {f.label}
                        </span>
                        <div className="flex items-center gap-2 shrink-0">
                          {hidden && (
                            <button
                              onClick={() => toggleFieldReveal(f.id)}
                              title={
                                revealed ? t("Hide value") : t("Reveal value")
                              }
                              className="text-vault-muted hover:text-vault-text transition-colors"
                            >
                              {revealed ? (
                                <IconEyeOff className="w-3.5 h-3.5" />
                              ) : (
                                <IconEye className="w-3.5 h-3.5" />
                              )}
                            </button>
                          )}
                          <button
                            onClick={() => copyFieldValue(f)}
                            disabled={!f.value}
                            title={
                              copiedField === f.id ? t("Copied") : t("Copy value")
                            }
                            className={`transition-colors disabled:opacity-30 ${
                              copiedField === f.id
                                ? "text-vault-ok"
                                : "text-vault-muted hover:text-vault-text"
                            }`}
                          >
                            {copiedField === f.id ? (
                              <IconCheck className="w-3.5 h-3.5" />
                            ) : (
                              <IconCopy className="w-3.5 h-3.5" />
                            )}
                          </button>
                          <button
                            onClick={() => removeCustomField(f)}
                            title={t("Delete field")}
                            aria-label={t("Delete field")}
                            className="text-vault-muted hover:text-vault-danger transition-colors"
                          >
                            <IconTrash2 className="w-3.5 h-3.5" />
                          </button>
                        </div>
                      </div>
                      <p
                        className={`mt-1 text-sm text-vault-text break-all ${
                          hidden || f.kind === "text" ? "font-mono" : ""
                        }`}
                      >
                        {display}
                      </p>
                    </div>
                  );
                })}
              </div>
            ) : (
              <p className="text-xs text-vault-muted px-1">
                {t("No custom fields")}
              </p>
            )}
          </div>

          {/* Attachments */}
          <div className="border-t border-vault-border pt-4">
            <AttachmentsPanel entryId={entry.id} />
          </div>

          {/* IconHistory */}
          <div className="border-t border-vault-border pt-4">
            <EntryHistoryPanel
              entryId={entry.id}
              entryTitle={entry.title}
              refreshKey={historyVersion}
            />
          </div>

          {/* Folder assignment */}
          {folders.length > 0 && entry.entry_kind !== "folder" && (
            <div className="border-t border-vault-border pt-4">
              <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest mb-2 flex items-center gap-2">
                <IconFolder className="w-3.5 h-3.5" /> {t("Folder")}
              </p>
              <select
                defaultValue={entry.folder_id ?? ""}
                onChange={(e) => moveToFolder(e.target.value || undefined)}
                disabled={movingFolder}
                className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2.5
 text-vault-text text-sm focus:border-vault-accent focus:outline-none
 disabled:opacity-50"
              >
                <option value="">{t("No folder (unfiled)")}</option>
                {folders.map((f) => (
                  <option key={f.id} value={f.id}>
                    {f.title}
                  </option>
                ))}
              </select>
            </div>
          )}

          {/* Share via Sync */}
          <div className="pt-4 border-t border-vault-border">
            {!showSyncShare ? (
              <button
                onClick={async () => {
                  setShowSyncShare(true);
                  try {
                    const resolved = await api.syncResolveAdminAddress();
                    if (resolved) setSyncAddress(resolved);
                  } catch {
                    /* sync not started, or no admin paired yet, leave the field empty for manual entry */
                  }
                }}
                className="flex items-center gap-2 text-vault-muted hover:text-vault-accent text-sm transition-colors"
              >
                <IconRefreshCw className="w-4 h-4" /> {t("Share via Sync")}
              </button>
            ) : (
              <div className="bg-vault-surface border border-vault-border rounded-xl p-4 space-y-3 fade-in">
                <p className="text-sm text-vault-text">
                  {syncMode === "update"
                    ? t("Push this edit of {title} to paired devices", {
                        title: entry.title,
                      })
                    : t("Share {title} with paired devices", {
                        title: entry.title,
                      })}
                </p>
                <p className="text-xs text-vault-muted">
                  {t(
                    "Sends this entry to the sync admin device for approval. Nothing changes on other devices until the admin approves it there.",
                  )}
                </p>
                <div className="flex gap-2 text-xs">
                  <button
                    onClick={() => setSyncMode("create")}
                    className={`flex-1 rounded-lg py-1.5 border transition-colors ${
                      syncMode === "create"
                        ? "bg-vault-accent/15 border-vault-accent/40 text-vault-accent"
                        : "bg-vault-bg border-vault-border text-vault-muted"
                    }`}
                  >
                    {t("New entry there")}
                  </button>
                  <button
                    onClick={() => setSyncMode("update")}
                    className={`flex-1 rounded-lg py-1.5 border transition-colors ${
                      syncMode === "update"
                        ? "bg-vault-accent/15 border-vault-accent/40 text-vault-accent"
                        : "bg-vault-bg border-vault-border text-vault-muted"
                    }`}
                  >
                    {t("Edit to existing entry")}
                  </button>
                </div>
                {syncMode === "update" && (
                  <p className="text-xs text-vault-muted">
                    {t(
                      'Only pick this if paired devices already have this entry from an earlier share. Otherwise use "New entry there".',
                    )}
                  </p>
                )}
                <div>
                  <label className="text-xs text-vault-muted">
                    {t(
                      "Admin device address (ip:port), optional if already paired",
                    )}
                  </label>
                  <input
                    value={syncAddress}
                    onChange={(e) => setSyncAddress(e.target.value)}
                    placeholder="192.168.1.10:51824"
                    className="w-full mt-1 bg-vault-bg border border-vault-border rounded-lg px-3 py-1.5
 text-xs text-vault-text placeholder:text-vault-muted/60 focus:outline-none focus:border-vault-accent"
                  />
                </div>
                {syncResult && (
                  <p
                    className={`text-xs ${syncResult.startsWith(t("Sent")) ? "text-vault-ok" : "text-vault-danger"}`}
                  >
                    {syncResult}
                  </p>
                )}
                <div className="flex gap-3">
                  <button
                    onClick={() => {
                      setShowSyncShare(false);
                      setSyncResult(null);
                    }}
                    className="flex-1 bg-vault-surface border border-vault-border rounded-xl py-2 text-sm text-vault-muted"
                  >
                    {t("Cancel")}
                  </button>
                  <button
                    onClick={shareViaSync}
                    disabled={syncBusy}
                    className="flex-1 bg-vault-accent/10 border border-vault-accent/30 hover:bg-vault-accent/20
 rounded-xl py-2 text-sm text-vault-accent font-medium disabled:opacity-50"
                  >
                    {syncBusy ? t("Sending...") : t("Send for Approval")}
                  </button>
                </div>
              </div>
            )}
          </div>

          {/* Move to Trash */}
          <div className="pt-4 border-t border-vault-border">
            {!confirmDel ? (
              <button
                onClick={() => setConfirmDel(true)}
                className="flex items-center gap-2 text-vault-muted hover:text-vault-danger text-sm transition-colors"
              >
                <IconTrash2 className="w-4 h-4" /> {t("Move to Trash")}
              </button>
            ) : (
              <div className="bg-vault-danger/5 border border-vault-danger/30 rounded-xl p-4 space-y-3 fade-in">
                <p className="text-vault-danger text-sm flex items-center gap-2">
                  <IconShieldAlert className="w-4 h-4" />
                  {t("Move {title} to Trash?", { title: entry.title })}
                </p>
                <p className="text-xs text-vault-muted">
                  {t(
                    "The entry will remain fully encrypted and can be restored from the Trash at any time. To permanently delete it, use the Trash screen.",
                  )}
                </p>
                <label className="flex items-center gap-2 text-xs text-vault-muted cursor-pointer">
                  <input
                    type="checkbox"
                    checked={alsoProposeDelete}
                    onChange={(e) => setAlsoProposeDelete(e.target.checked)}
                    className="accent-vault-accent"
                  />
                  {t("Also propose this deletion to paired devices via Sync")}
                </label>
                <div className="flex gap-3">
                  <button
                    onClick={() => setConfirmDel(false)}
                    className="flex-1 bg-vault-surface border border-vault-border rounded-xl py-2 text-sm text-vault-muted"
                  >
                    {t("Cancel")}
                  </button>
                  <button
                    onClick={async () => {
                      onDelete(entry.id);
                      // Best effort only: this component unmounts in the same
                      // tick once the entry leaves the list, so there is no
                      // reliable place to report a propose failure here.
                      if (alsoProposeDelete) {
                        try {
                          const address =
                            (await api.syncResolveAdminAddress()) ?? "";
                          await api.syncProposeDelete(
                            entry.id,
                            entry.tier,
                            address,
                          );
                        } catch {
                          /* nothing left to report to */
                        }
                      }
                    }}
                    className="flex-1 bg-vault-danger/20 border border-vault-danger/40 hover:bg-vault-danger/30
 rounded-xl py-2 text-sm text-vault-danger font-medium"
                  >
                    {t("Move to Trash")}
                  </button>
                </div>
              </div>
            )}
          </div>
        </div>
      </div>
    </div>
  );
}

function InfoCard({
  label,
  children,
  actions,
}: {
  label: string;
  children: React.ReactNode;
  actions?: React.ReactNode;
}) {
  return (
    <div className="bg-vault-surface border border-vault-border rounded-xl p-4">
      <div className="flex items-center justify-between mb-2">
        <p className="text-xs text-vault-muted uppercase tracking-widest">
          {label}
        </p>
        {actions}
      </div>
      {children}
    </div>
  );
}

function ActionBtn({
  onClick,
  title,
  children,
}: {
  onClick: () => void;
  title: string;
  children: React.ReactNode;
}) {
  return (
    <button
      onClick={onClick}
      title={title}
      className="bg-vault-card border border-vault-border hover:border-vault-accent/40
 text-vault-muted hover:text-vault-text rounded-lg p-1.5 transition-colors"
    >
      {children}
    </button>
  );
}

// Graphical cards
// Credit cards and identities get a real looking card at the top of the detail
// view. Values come from the entry's custom fields (the template labels set up
// in entry-kinds.ts), so the card is only as good as what was stored.

function cardDigits(raw: string): string {
  return raw.replace(/\D/g, "");
}

function formatCardNumber(raw: string): string {
  const d = cardDigits(raw);
  if (!d) return "";
  if (/^3[47]/.test(d)) {
    return [d.slice(0, 4), d.slice(4, 10), d.slice(10, 15)]
      .filter(Boolean)
      .join(" ");
  }
  return d.replace(/(.{4})/g, "$1 ").trim();
}

function maskedCardNumber(raw: string): string {
  const d = cardDigits(raw);
  if (!d) return "";
  const tail = d.slice(-4).padStart(4, "•");
  if (/^3[47]/.test(d)) return `•••• •••••• ${tail}`;
  return `•••• •••• •••• ${tail}`;
}

function detectCardBrand(raw: string): string {
  const d = cardDigits(raw);
  if (/^4/.test(d)) return "VISA";
  if (/^(5[1-5]|2(2[2-9]|[3-6][0-9]|7[01]|720))/.test(d)) return "MASTERCARD";
  if (/^3[47]/.test(d)) return "AMEX";
  if (/^(6011|65|64[4-9])/.test(d)) return "DISCOVER";
  return "CARD";
}

function maskSecret(raw: string): string {
  const compact = raw.replace(/\s+/g, "");
  if (!compact) return "";
  if (compact.length <= 4) return "••••";
  return `•••• ${compact.slice(-4)}`;
}

function initials(name: string): string {
  const parts = name.trim().split(/\s+/).filter(Boolean).slice(0, 2);
  if (parts.length === 0) return "ID";
  return parts.map((p) => p[0]?.toUpperCase() ?? "").join("");
}

function CreditCardVisual({
  holder,
  number,
  expiry,
  issuer,
  revealed,
  onToggleReveal,
}: {
  holder: string;
  number: string;
  expiry: string;
  issuer: string;
  revealed: boolean;
  onToggleReveal: () => void;
}) {
  const { t } = useI18n();
  const brand = detectCardBrand(number);
  const display = revealed
    ? formatCardNumber(number) || "•••• •••• •••• ••••"
    : maskedCardNumber(number) || "•••• •••• •••• ••••";

  return (
    <div
      className="relative overflow-hidden rounded-2xl border border-[#4a3b1f] shadow-xl"
      style={{
        background:
          "radial-gradient(120% 140% at 85% 0%, #6b5222 0%, #3a2d14 38%, #17130c 100%)",
      }}
    >
      <div className="pointer-events-none absolute -right-16 -top-20 h-56 w-56 rounded-full border border-[#d4b26a]/10" />
      <div className="pointer-events-none absolute -right-8 -top-12 h-40 w-40 rounded-full border border-[#d4b26a]/10" />

      <div className="relative p-5">
        <div className="flex items-start justify-between gap-3">
          <div className="min-w-0">
            <p className="text-[9px] uppercase tracking-[0.28em] text-[#c9b07a]/70">
              {t("Issuer")}
            </p>
            <p className="mt-0.5 truncate text-sm font-medium text-[#f3e7cd]">
              {issuer || "Mithrad Bank"}
            </p>
          </div>
          <div className="flex shrink-0 items-center gap-2">
            <span className="text-xs font-semibold tracking-[0.2em] text-[#e8d6ab]">
              {brand}
            </span>
            <button
              onClick={onToggleReveal}
              title={
                revealed ? t("Hide card number") : t("Show card number")
              }
              className="text-[#c9b07a]/70 transition-colors hover:text-[#f3e7cd]"
            >
              {revealed ? (
                <IconEyeOff className="w-4 h-4" />
              ) : (
                <IconEye className="w-4 h-4" />
              )}
            </button>
          </div>
        </div>

        <div className="mt-4 flex items-center gap-3">
          <svg width="42" height="30" viewBox="0 0 42 30" aria-hidden="true">
            <defs>
              <linearGradient
                id="mithrad-card-chip"
                x1="0"
                y1="0"
                x2="1"
                y2="1"
              >
                <stop offset="0%" stopColor="#f2dc9a" />
                <stop offset="50%" stopColor="#c9a85c" />
                <stop offset="100%" stopColor="#e8cf8a" />
              </linearGradient>
            </defs>
            <rect
              x="1"
              y="1"
              width="40"
              height="28"
              rx="5"
              fill="url(#mithrad-card-chip)"
              stroke="#8a6f43"
            />
            <path
              d="M1 10.5h40M1 19.5h40M14 1v28M28 1v28"
              stroke="#8a6f43"
              strokeWidth="1"
              opacity="0.65"
            />
          </svg>
          <svg
            width="18"
            height="18"
            viewBox="0 0 18 18"
            fill="none"
            stroke="#d8c08a"
            strokeWidth="1.4"
            strokeLinecap="round"
            aria-hidden="true"
          >
            <path d="M3.5 6c1.6 1.8 1.6 4.2 0 6" opacity="0.55" />
            <path d="M6.5 4.5c2.6 2.7 2.6 6.3 0 9" opacity="0.75" />
            <path d="M9.5 3c3.5 3.6 3.5 8.4 0 12" />
          </svg>
        </div>

        <p className="mt-4 break-all font-mono text-base leading-relaxed tracking-[0.14em] text-[#f7eeda] sm:text-lg">
          {display}
        </p>

        <div className="mt-4 flex items-end justify-between gap-4">
          <div className="min-w-0">
            <p className="text-[9px] uppercase tracking-[0.22em] text-[#c9b07a]/60">
              {t("Cardholder")}
            </p>
            <p className="mt-0.5 truncate text-xs uppercase tracking-wide text-[#f3e7cd] sm:text-sm">
              {holder || t("Not set")}
            </p>
          </div>
          <div className="shrink-0 text-end">
            <p className="text-[9px] uppercase tracking-[0.22em] text-[#c9b07a]/60">
              {t("Valid thru")}
            </p>
            <p className="mt-0.5 font-mono text-xs text-[#f3e7cd] sm:text-sm">
              {expiry || "••/••"}
            </p>
          </div>
        </div>
      </div>
    </div>
  );
}

function IdentityCardVisual({
  fullName,
  dob,
  idNumber,
  address,
  revealed,
  onToggleReveal,
}: {
  fullName: string;
  dob: string;
  idNumber: string;
  address: string;
  revealed: boolean;
  onToggleReveal: () => void;
}) {
  const { t } = useI18n();
  const idDisplay = idNumber
    ? revealed
      ? idNumber
      : maskSecret(idNumber)
    : t("Not set");

  return (
    <div
      className="relative overflow-hidden rounded-2xl border border-[#3a3325] shadow-xl"
      style={{
        background:
          "radial-gradient(140% 160% at 10% 0%, #2a2318 0%, #191611 45%, #0f0d0a 100%)",
      }}
    >
      <div className="pointer-events-none absolute -bottom-24 -right-16 h-56 w-56 rounded-full border border-[#d4b26a]/10" />

      <div className="relative p-5">
        <div className="flex items-start justify-between gap-3">
          <div>
            <p className="text-[9px] uppercase tracking-[0.28em] text-[#c9b07a]/70">
              {t("Identity Card")}
            </p>
            <p className="mt-0.5 text-xs text-[#c9b07a]">
              {t("Mithrad Secure ID")}
            </p>
          </div>
          <button
            onClick={onToggleReveal}
            title={revealed ? t("Hide ID number") : t("Show ID number")}
            className="text-[#c9b07a]/70 transition-colors hover:text-[#f3e7cd] shrink-0"
          >
            {revealed ? (
              <IconEyeOff className="w-4 h-4" />
            ) : (
              <IconEye className="w-4 h-4" />
            )}
          </button>
        </div>

        <div className="mt-4 flex items-start gap-4">
          <div className="flex h-16 w-16 shrink-0 items-center justify-center rounded-xl border border-[#d4b26a]/25 bg-[#d4b26a]/10 font-mono text-lg text-[#e8d6ab]">
            {initials(fullName)}
          </div>
          <div className="min-w-0 flex-1">
            <p className="text-[9px] uppercase tracking-[0.22em] text-[#c9b07a]/60">
              {t("Full name")}
            </p>
            <p className="mt-0.5 truncate text-sm font-medium uppercase tracking-wide text-[#f3e7cd]">
              {fullName || t("Not set")}
            </p>

            <div className="mt-3 grid grid-cols-2 gap-3">
              <div className="min-w-0">
                <p className="text-[9px] uppercase tracking-[0.22em] text-[#c9b07a]/60">
                  {t("Date of birth")}
                </p>
                <p className="mt-0.5 font-mono text-xs text-[#f3e7cd] truncate">
                  {dob || t("Not set")}
                </p>
              </div>
              <div className="min-w-0">
                <p className="text-[9px] uppercase tracking-[0.22em] text-[#c9b07a]/60">
                  {t("ID / Passport")}
                </p>
                <p className="mt-0.5 font-mono text-xs text-[#f3e7cd] break-all">
                  {idDisplay}
                </p>
              </div>
            </div>
          </div>
        </div>

        <div className="mt-4 border-t border-[#d4b26a]/15 pt-3">
          <p className="text-[9px] uppercase tracking-[0.22em] text-[#c9b07a]/60">
            {t("Address")}
          </p>
          <p className="mt-0.5 break-words text-xs leading-relaxed text-[#e6d8b8]">
            {address || t("Not set")}
          </p>
        </div>
      </div>
    </div>
  );
}
