// src/components/AdvancedSearch.tsx
// Advanced search bar with:
// Free-text search across title / username / URL / tags / notes
// Filter chips: entry type, has-TOTP, favorites, expired
// Smart query prefixes: tag:work type:ssh expired:yes
// totp:yes fav:yes (can be combined with free text)
//
// The component is purely presentational, it receives the full entries list
// and outputs a filtered, sorted subset. No IPC calls are made here; all
// filtering happens locally on already-loaded EntrySummary objects.

import { useState, useMemo, useRef, useEffect } from "react";
import {
  IconClock,
  IconFilter,
  IconFingerprint,
  IconSearch,
  IconStar,
  IconX,
} from "../lib/icons";
import type { EntrySummary, EntryKind } from "../lib/tauri-bridge";
import EntryKindIcon from "./EntryKindIcon";
import { ALL_KINDS } from "../lib/entry-kinds";
import { useI18n } from "../lib/i18n";

// Types

export interface SearchFilters {
  query: string; // free text (prefix tokens stripped)
  kinds: Set<EntryKind>; // empty = all
  onlyFavs: boolean;
  onlyTotp: boolean;
  onlyExpired: boolean;
  onlyExpiringSoon: boolean;
}

const EMPTY_FILTERS: SearchFilters = {
  query: "",
  kinds: new Set(),
  onlyFavs: false,
  onlyTotp: false,
  onlyExpired: false,
  onlyExpiringSoon: false,
};

function hasActiveFilter(f: SearchFilters): boolean {
  return (
    f.query !== "" ||
    f.kinds.size > 0 ||
    f.onlyFavs ||
    f.onlyTotp ||
    f.onlyExpired ||
    f.onlyExpiringSoon
  );
}

// Parser

const KIND_ALIASES: Record<string, EntryKind> = {
  login: "login",
  password: "login",
  pass: "login",
  card: "credit_card",
  credit: "credit_card",
  creditcard: "credit_card",
  identity: "identity",
  id: "identity",
  person: "identity",
  ssh: "ssh_key",
  key: "ssh_key",
  sshkey: "ssh_key",
  note: "secure_note",
  securenote: "secure_note",
  folder: "folder",
};

export function parseQuery(raw: string): SearchFilters {
  const f = { ...EMPTY_FILTERS, kinds: new Set<EntryKind>() };
  const tokens: string[] = [];

  for (const token of raw.trim().split(/\s+/)) {
    const [prefix, ...rest] = token.split(":");
    const val = rest.join(":").toLowerCase();

    if (!val) {
      tokens.push(token);
      continue;
    }

    switch (prefix.toLowerCase()) {
      case "type":
      case "kind": {
        const k = KIND_ALIASES[val.replace(/_/g, "")];
        if (k) f.kinds.add(k);
        break;
      }
      case "tag":
        tokens.push(val);
        break; // tag:work -> search in tags for "work"
      case "expired":
        if (val === "yes" || val === "true" || val === "1")
          f.onlyExpired = true;
        break;
      case "expiring":
        if (val === "yes" || val === "true" || val === "1")
          f.onlyExpiringSoon = true;
        break;
      case "totp":
      case "2fa":
        if (val === "yes" || val === "true" || val === "1") f.onlyTotp = true;
        break;
      case "fav":
      case "favorite":
      case "starred":
        if (val === "yes" || val === "true" || val === "1") f.onlyFavs = true;
        break;
      default:
        tokens.push(token);
    }
  }

  f.query = tokens.join(" ").trim().toLowerCase();
  return f;
}

// Filter function

export function applyFilters(
  entries: EntrySummary[],
  f: SearchFilters,
): EntrySummary[] {
  return entries.filter((e) => {
    if (f.kinds.size > 0 && !f.kinds.has(e.entry_kind)) return false;
    if (f.onlyFavs && !e.favorite) return false;
    if (f.onlyTotp && !e.has_totp) return false;
    if (
      f.onlyExpired &&
      !(e.days_until_expiry !== null && e.days_until_expiry < 0)
    )
      return false;
    if (f.onlyExpiringSoon) {
      const soon =
        e.days_until_expiry !== null &&
        e.days_until_expiry >= 0 &&
        e.days_until_expiry <= 7;
      if (!soon) return false;
    }
    if (f.query) {
      const q = f.query;
      if (
        !e.title.toLowerCase().includes(q) &&
        !e.username.toLowerCase().includes(q) &&
        !e.url.toLowerCase().includes(q) &&
        !e.tags.some((t) => t.toLowerCase().includes(q))
      )
        return false;
    }
    return true;
  });
}

// Component

interface Props {
  value: string;
  onChange: (raw: string) => void;
  filters: SearchFilters;
  total: number;
  matching: number;
}

export default function AdvancedSearch({
  value,
  onChange,
  filters,
  total,
  matching,
}: Props) {
  const { t } = useI18n();
  const [showPanel, setShowPanel] = useState(false);
  const ref = useRef<HTMLDivElement>(null);

  // Close on outside click
  useEffect(() => {
    const handler = (e: MouseEvent) => {
      if (ref.current && !ref.current.contains(e.target as Node))
        setShowPanel(false);
    };
    document.addEventListener("mousedown", handler);
    return () => document.removeEventListener("mousedown", handler);
  }, []);

  const active = hasActiveFilter(filters);

  const toggleKind = (kind: EntryKind) => {
    const q = value;
    const tags = Array.from(filters.kinds);
    const idx = tags.indexOf(kind);
    if (idx >= 0) tags.splice(idx, 1);
    else tags.push(kind);
    // Rebuild query string preserving free text, replacing type: tokens
    const base = q
      .replace(/\btype:\S+/g, "")
      .replace(/\bkind:\S+/g, "")
      .trim();
    const newQ = [
      ...(base ? [base] : []),
      ...tags.map((k) => `type:${k}`),
    ].join(" ");
    onChange(newQ);
  };

  const setFlag = (flag: string, on: boolean) => {
    const base = value
      .replace(new RegExp(`\\b${flag}:(?:yes|no|true|false|\\d)`, "gi"), "")
      .trim();
    onChange(on ? `${base} ${flag}:yes`.trim() : base);
  };

  return (
    <div ref={ref} className="relative flex-1 min-w-[11rem] max-w-sm">
      {/* Input */}
      <div
        className={`flex items-center gap-2 bg-vault-card border rounded-xl px-3 py-2 transition-colors
 ${active ? "border-vault-accent/40" : "border-vault-border"}`}
      >
        <IconSearch className="w-3.5 h-3.5 text-vault-muted shrink-0" />
        <input
          value={value}
          onChange={(e) => onChange(e.target.value)}
          onFocus={() => setShowPanel(true)}
          placeholder={t(
            "Search, or type:ssh tag:work expired:yes...",
          )}
          data-search
          className="flex-1 bg-transparent text-vault-text text-xs placeholder:text-vault-muted
 focus:outline-none min-w-0"
        />
        {active && (
          <button
            onClick={() => onChange("")}
            aria-label={t("Clear search")}
            className="text-vault-muted hover:text-vault-text transition-colors shrink-0"
          >
            <IconX className="w-3.5 h-3.5" />
          </button>
        )}
        <button
          onClick={() => setShowPanel((v) => !v)}
          aria-label={t("Show filters")}
          className={`shrink-0 transition-colors ${active ? "text-vault-accent" : "text-vault-muted hover:text-vault-text"}`}
        >
          <IconFilter className="w-3.5 h-3.5" />
        </button>
      </div>

      {/* Result count */}
      {active && (
        <span className="absolute -bottom-4 start-3 text-xs text-vault-muted">
          {t("{matching} of {total} shown", { matching, total })}
        </span>
      )}

      {/* Filter panel */}
      {showPanel && (
        <div
          className="absolute top-full start-0 end-0 mt-2 bg-vault-surface border border-vault-border
 rounded-2xl shadow-2xl z-30 p-4 space-y-4 fade-in w-72"
        >
          {/* Entry types */}
          <div>
            <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest mb-2">
              {t("Entry type")}
            </p>
            <div className="flex flex-wrap gap-1.5">
              {ALL_KINDS.map((meta) => (
                <button
                  key={meta.kind}
                  onClick={() => toggleKind(meta.kind)}
                  className={`flex items-center gap-1.5 text-xs px-2.5 py-1.5 rounded-lg border transition-all
 ${
   filters.kinds.has(meta.kind)
     ? "border-vault-accent/50 bg-vault-accent/10 text-vault-accent"
     : "border-vault-border text-vault-muted hover:text-vault-text"
 }`}
                >
                  <EntryKindIcon kind={meta.kind} className="w-3 h-3" />
                  {t(meta.label)}
                </button>
              ))}
            </div>
          </div>

          {/* Quick flags */}
          <div>
            <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest mb-2">
              {t("Filter by")}
            </p>
            <div className="flex flex-wrap gap-1.5">
              <FilterChip
                active={filters.onlyFavs}
                onClick={() => setFlag("fav", !filters.onlyFavs)}
                icon={<IconStar className="w-3 h-3" />}
                label={t("Favorites")}
              />
              <FilterChip
                active={filters.onlyTotp}
                onClick={() => setFlag("totp", !filters.onlyTotp)}
                icon={<IconFingerprint className="w-3 h-3" />}
                label={t("Has 2FA")}
              />
              <FilterChip
                active={filters.onlyExpired}
                onClick={() => setFlag("expired", !filters.onlyExpired)}
                icon={<IconClock className="w-3 h-3 text-vault-warn" />}
                label={t("Expired")}
                warn
              />
              <FilterChip
                active={filters.onlyExpiringSoon}
                onClick={() => setFlag("expiring", !filters.onlyExpiringSoon)}
                icon={<IconClock className="w-3 h-3 text-vault-warn" />}
                label={t("Expiring soon")}
                warn
              />
            </div>
          </div>

          {/* Query help */}
          <div className="border-t border-vault-border pt-3">
            <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest mb-1.5">
              {t("Smart prefix search")}
            </p>
            <div className="grid grid-cols-2 gap-x-3 gap-y-0.5 text-xs text-vault-muted font-mono">
              {[
                ["type:ssh", t("SSH keys")],
                ["tag:work", t("Tag work")],
                ["expired:yes", t("Expired passwords")],
                ["totp:yes", t("Entries with 2FA")],
                ["fav:yes", t("Starred entries")],
              ].map(([q, desc]) => (
                <button
                  key={q}
                  onClick={() => {
                    onChange(value ? `${value} ${q}` : q);
                  }}
                  className="text-start hover:text-vault-accent transition-colors py-0.5"
                >
                  <span className="text-vault-accent">{q}</span>
                  <span className="text-vault-muted font-sans ms-1">
                    - {desc}
                  </span>
                </button>
              ))}
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

function FilterChip({
  active,
  onClick,
  icon,
  label,
  danger,
  warn,
}: {
  active: boolean;
  onClick: () => void;
  icon: React.ReactNode;
  label: string;
  danger?: boolean;
  warn?: boolean;
}) {
  const activeClass = danger
    ? "border-vault-danger/50 bg-vault-danger/10 text-vault-danger"
    : warn
      ? "border-vault-warn/50 bg-vault-warn/10 text-vault-warn"
      : "border-vault-accent/50 bg-vault-accent/10 text-vault-accent";

  return (
    <button
      onClick={onClick}
      className={`flex items-center gap-1.5 text-xs px-2.5 py-1.5 rounded-lg border transition-all
 ${active ? activeClass : "border-vault-border text-vault-muted hover:text-vault-text"}`}
    >
      {icon} {label}
    </button>
  );
}
