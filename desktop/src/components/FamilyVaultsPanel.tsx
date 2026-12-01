// src/components/FamilyVaultsPanel.tsx
// Family Mode: pick, create, rename, and delete named vault files.
// Each vault is a fully independent AES-256-GCM encrypted file, see
// vault_registry.rs for the security boundary explanation.

import { useState, useEffect } from "react";
import {
  IconAlertTriangle,
  IconCheck,
  IconChevronRight,
  IconCrown,
  IconEdit3,
  IconLogIn,
  IconPlus,
  IconTrash2,
  IconX,
} from "../lib/icons";
import { IconVault } from "../lib/icons";
import type { VaultMeta } from "../lib/tauri-bridge";
import * as api from "../lib/tauri-bridge";
import { useI18n } from "../lib/i18n";

// Preset colours for vault avatars
const PALETTE = [
  "#d4b26a",
  "#4ade80",
  "#60a5fa",
  "#f87171",
  "#c084fc",
  "#f59e0b",
  "#34d399",
  "#fb923c",
];

interface Props {
  /** Called after switch_vault so the parent can close Settings and go to unlock */
  onSwitched: () => void;
}

export default function FamilyVaultsPanel({ onSwitched }: Props) {
  const { t } = useI18n();
  const [vaults, setVaults] = useState<VaultMeta[]>([]);
  const [current, setCurrent] = useState<VaultMeta | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [creating, setCreating] = useState(false);

  const load = async () => {
    setLoading(true);
    try {
      const [all, cur] = await Promise.all([
        api.listVaults(),
        api.currentVaultMeta(),
      ]);
      setVaults(all);
      setCurrent(cur);
    } catch (e: any) {
      setError(String(e));
    }
    setLoading(false);
  };

  useEffect(() => {
    load();
  }, []);

  if (loading) {
    return (
      <div className="flex justify-center py-8">
        <span className="w-5 h-5 border-2 border-vault-muted border-t-vault-accent rounded-full animate-spin" />
      </div>
    );
  }

  return (
    <div className="space-y-4 fade-in">
      {error && (
        <div
          className="flex items-center gap-2 text-xs text-vault-danger bg-vault-danger/5
 border border-vault-danger/20 rounded-xl px-3 py-2"
        >
          <IconAlertTriangle className="w-3.5 h-3.5 shrink-0" /> {error}
          <button onClick={() => setError(null)} className="ms-auto underline">
            {t("Dismiss")}
          </button>
        </div>
      )}

      <div className="bg-vault-surface border border-vault-border rounded-2xl overflow-hidden">
        <div className="px-4 py-2.5 border-b border-vault-border flex items-center justify-between">
          <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest">
            {t("Vaults")}
          </p>
          <button
            onClick={() => setCreating(true)}
            className="flex items-center gap-1 text-xs text-vault-accent hover:text-vault-accent/80 transition-colors"
          >
            <IconPlus className="w-3.5 h-3.5" /> {t("New vault")}
          </button>
        </div>

        {vaults.length === 0 && (
          <p className="text-xs text-vault-muted text-center py-6">
            {t("No vaults found.")}
          </p>
        )}

        <div className="divide-y divide-vault-border">
          {vaults.map((v) => (
            <VaultRow
              key={v.filename}
              meta={v}
              isCurrent={current?.filename === v.filename}
              onSwitched={() => {
                onSwitched();
              }}
              onChanged={load}
              onError={setError}
            />
          ))}
        </div>
      </div>

      {creating && (
        <CreateVaultForm
          onCreated={() => {
            setCreating(false);
            load();
          }}
          onCancel={() => setCreating(false)}
          onError={setError}
        />
      )}

      <div className="bg-vault-card border border-vault-border rounded-xl px-4 py-3">
        <p className="text-xs text-vault-muted leading-relaxed">
          {t("Each vault is a")}{" "}
          <strong className="text-vault-text">
            {t("completely independent")}
          </strong>{" "}
          {t(
            "encrypted file with its own master password, auth chain, and Seed B. Switching vaults locks the current one first. Deleting a vault permanently removes the file, make sure you have a backup.",
          )}
        </p>
      </div>
    </div>
  );
}

// Vault row

function VaultRow({
  meta,
  isCurrent,
  onSwitched,
  onChanged,
  onError,
}: {
  meta: VaultMeta;
  isCurrent: boolean;
  onSwitched: () => void;
  onChanged: () => void;
  onError: (e: string) => void;
}) {
  const [renaming, setRenaming] = useState(false);
  const [newName, setNewName] = useState(meta.name);
  const [confirming, setConfirming] = useState(false);
  const [working, setWorking] = useState(false);
  const { t } = useI18n();

  const switchTo = async () => {
    if (isCurrent) return;
    setWorking(true);
    try {
      await api.switchVault(meta.filename);
      onSwitched();
    } catch (e: any) {
      onError(String(e));
    }
    setWorking(false);
  };

  const rename = async () => {
    if (!newName.trim()) return;
    setWorking(true);
    try {
      await api.renameVault(meta.filename, newName.trim());
      setRenaming(false);
      onChanged();
    } catch (e: any) {
      onError(String(e));
    }
    setWorking(false);
  };

  const del = async () => {
    setWorking(true);
    try {
      await api.deleteVault(meta.filename);
      setConfirming(false);
      onChanged();
    } catch (e: any) {
      onError(String(e));
    }
    setWorking(false);
  };

  return (
    <div className="flex items-center gap-3 px-4 py-3">
      {/* Colour avatar */}
      <div
        className="w-8 h-8 rounded-xl flex items-center justify-center shrink-0 text-on-accent text-xs font-bold"
        style={{ background: meta.color }}
      >
        {meta.name.charAt(0).toUpperCase()}
      </div>

      {/* Name + labels */}
      <div className="flex-1 min-w-0">
        {renaming ? (
          <div className="flex items-center gap-2">
            <input
              value={newName}
              onChange={(e) => setNewName(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === "Enter") rename();
                if (e.key === "Escape") setRenaming(false);
              }}
              autoFocus
              className="flex-1 bg-vault-card border border-vault-border rounded-lg px-2 py-1
 text-sm text-vault-text focus:border-vault-accent focus:outline-none"
            />
            <button
              onClick={rename}
              disabled={working || !newName.trim()}
              className="text-vault-ok hover:text-vault-ok/80 transition-colors disabled:opacity-40"
            >
              <IconCheck className="w-4 h-4" />
            </button>
            <button
              onClick={() => {
                setRenaming(false);
                setNewName(meta.name);
              }}
              className="text-vault-muted hover:text-vault-text transition-colors"
            >
              <IconX className="w-4 h-4" />
            </button>
          </div>
        ) : (
          <div className="flex items-center gap-2">
            <p className="text-sm font-medium text-vault-text truncate">
              {meta.name}
            </p>
            {meta.is_admin && (
              <IconCrown className="w-3 h-3 text-vault-warn shrink-0" />
            )}
            {isCurrent && (
              <span
                className="text-xs bg-vault-ok/10 border border-vault-ok/20 text-vault-ok
 rounded px-1.5 py-0.5 shrink-0"
              >
                {t("active")}
              </span>
            )}
          </div>
        )}
        <p className="text-xs text-vault-muted truncate">{meta.filename}</p>
      </div>

      {/* Actions */}
      {!renaming && !confirming && (
        <div className="flex items-center gap-1.5 shrink-0">
          {!isCurrent && (
            <button
              onClick={switchTo}
              disabled={working}
              title={t("Switch to this vault")}
              className="text-vault-muted hover:text-vault-accent border border-vault-border
 hover:border-vault-accent/30 rounded-lg p-1.5 transition-colors disabled:opacity-40"
            >
              <IconLogIn className="w-3.5 h-3.5" />
            </button>
          )}
          <button
            onClick={() => setRenaming(true)}
            title={t("Rename")}
            className="text-vault-muted hover:text-vault-text border border-vault-border
 rounded-lg p-1.5 transition-colors"
          >
            <IconEdit3 className="w-3.5 h-3.5" />
          </button>
          <button
            onClick={() => setConfirming(true)}
            disabled={isCurrent}
            title={t("Delete")}
            className="text-vault-muted hover:text-vault-danger border border-vault-border
 hover:border-vault-danger/30 rounded-lg p-1.5 transition-colors disabled:opacity-40"
          >
            <IconTrash2 className="w-3.5 h-3.5" />
          </button>
        </div>
      )}

      {confirming && (
        <div className="flex items-center gap-2 shrink-0">
          <span className="text-xs text-vault-danger">
            {t("Delete forever?")}
          </span>
          <button
            onClick={del}
            disabled={working}
            className="text-xs text-vault-danger underline disabled:opacity-40"
          >
            {t("Yes")}
          </button>
          <button
            onClick={() => setConfirming(false)}
            className="text-xs text-vault-muted underline"
          >
            {t("No")}
          </button>
        </div>
      )}
    </div>
  );
}

// Create vault form

function CreateVaultForm({
  onCreated,
  onCancel,
  onError,
}: {
  onCreated: () => void;
  onCancel: () => void;
  onError: (e: string) => void;
}) {
  const [name, setName] = useState("");
  const [color, setColor] = useState(PALETTE[0]);
  const [isAdmin, setIsAdmin] = useState(false);
  const [working, setWorking] = useState(false);
  const { t } = useI18n();

  const create = async () => {
    if (!name.trim()) return;
    setWorking(true);
    try {
      await api.createNamedVault(name.trim(), color, isAdmin);
      onCreated();
    } catch (e: any) {
      onError(String(e));
    }
    setWorking(false);
  };

  return (
    <div className="bg-vault-surface border border-vault-border rounded-2xl p-4 space-y-4 fade-in">
      <p className="text-sm font-semibold text-vault-text flex items-center gap-2">
        <IconVault className="w-4 h-4" /> {t("New Vault")}
      </p>

      <input
        value={name}
        onChange={(e) => setName(e.target.value)}
        placeholder={t("Vault name (e.g. Family, Work, Kids)")}
        className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2.5
 text-sm text-vault-text focus:border-vault-accent focus:outline-none"
      />

      <div className="space-y-1.5">
        <p className="text-xs text-vault-muted">{t("Colour")}</p>
        <div className="flex gap-2 flex-wrap">
          {PALETTE.map((c) => (
            <button
              key={c}
              onClick={() => setColor(c)}
              className={`w-7 h-7 rounded-lg transition-all border-2
 ${color === c ? "border-white scale-110" : "border-transparent"}`}
              style={{ background: c }}
            />
          ))}
        </div>
      </div>

      <label className="flex items-center gap-2 cursor-pointer">
        <input
          type="checkbox"
          checked={isAdmin}
          onChange={(e) => setIsAdmin(e.target.checked)}
          className="accent-vault-accent"
        />
        <span className="text-xs text-vault-muted">
          {t("Mark as admin vault")}{" "}
          <span className="text-vault-muted">
            {t("(cosmetic crown badge only)")}
          </span>
        </span>
      </label>

      <div className="flex gap-2">
        <button
          onClick={onCancel}
          className="flex-1 bg-vault-card border border-vault-border text-vault-muted
 rounded-xl py-2.5 text-sm transition-colors hover:text-vault-text"
        >
          {t("Cancel")}
        </button>
        <button
          onClick={create}
          disabled={!name.trim() || working}
          className="flex-1 bg-vault-accent/10 border border-vault-accent/30 text-vault-accent
 rounded-xl py-2.5 text-sm font-medium hover:bg-vault-accent/20 transition-colors
 disabled:opacity-40"
        >
          {working ? t("Creating...") : t("Create Vault")}
        </button>
      </div>

      <p className="text-xs text-vault-muted leading-relaxed">
        {t(
          "This registers a new vault slot and switches to it. You'll be asked to set up a master password on the next step (the create-vault flow runs automatically).",
        )}
      </p>
    </div>
  );
}
