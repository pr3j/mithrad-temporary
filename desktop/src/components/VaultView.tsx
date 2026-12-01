// src/components/VaultView.tsx
import { formatDistanceToNow } from "date-fns";
import {
  IconAlertCircle,
  IconAlertTriangle,
  IconBarChart2,
  IconChevronRight,
  IconClock,
  IconGlobe,
  IconKey,
  IconLock,
  IconPlus,
  IconSettings,
  IconShield,
  IconStar,
  IconSun,
  IconMoon,
  IconTrash2,
  IconUpload,
  IconWand2,
} from "../lib/icons";
import { IconTag } from "../lib/icons";
import { useState, useMemo, useEffect } from "react";
import AdvancedSearch, { parseQuery, applyFilters } from "./AdvancedSearch";
import { useTheme } from "../hooks/useTheme";
import { useI18n } from "../lib/i18n";
import { EntryIcon } from "./EntryIcon";
import EntryKindIcon from "./EntryKindIcon";
import EntryCard from "./EntryCard";
import FolderGroup from "./FolderGroup";
import NewEntryTypePicker from "./NewEntryTypePicker";
import type { EntrySummary, Tier, EntryKind } from "../lib/tauri-bridge";
import * as api from "../lib/tauri-bridge";
import type { TierAccessBlock } from "../hooks/useVault";
import TierAccessBlockPanel from "./TierAccessBlockPanel";
import { LogoIcon } from "./LogoIcon";

interface Props {
  entries: EntrySummary[];
  activeTier: Tier;
  loading: boolean;
  trashCount: number;
  onTierChange: (tier: Tier) => void;
  onAddEntry: (kind: EntryKind) => void;
  onSelectEntry: (entry: EntrySummary) => void;
  onTogglePinned: (id: string) => void;
  onLock: () => void;
  onPanic: () => void;
  onGenerator: () => void;
  onReport: () => void;
  onSettings: () => void;
  onTrash: () => void;
  onImportExport: () => void;
  tierAccessBlock: TierAccessBlock | null;
  onSubmitTierPin: (tier: Tier, pin: string) => Promise<boolean>;
  /** Hidden-vault mode: a wrong password with a reveal gesture configured
   * was entered, so what's on screen is a fresh, fully-locked, EMPTY decoy
   * vault. Everything looks ordinary (covert requirement) but nothing can
   * be changed, the only live action is Lock, which returns to the unlock
   * field where the secret gesture (or the real password) restores the
   * real vault. */
  hiddenMode?: boolean;
}

const TIERS: { value: Tier; label: string; dot: string; accent: string }[] = [
  { value: "low", label: "Low", dot: "bg-vault-low", accent: "text-vault-low" },
  { value: "mid", label: "Mid", dot: "bg-vault-mid", accent: "text-vault-mid" },
  {
    value: "high",
    label: "High",
    dot: "bg-vault-high",
    accent: "text-vault-high",
  },
];

export default function VaultView({
  entries,
  activeTier,
  loading,
  trashCount,
  onTierChange,
  onAddEntry,
  onSelectEntry,
  onTogglePinned,
  onLock,
  onPanic,
  onGenerator,
  onReport,
  onSettings,
  onTrash,
  onImportExport,
  tierAccessBlock,
  onSubmitTierPin,
  hiddenMode,
}: Props) {
  // One flag for every "does this control actually do anything" decision
  // below. In hidden mode the decoy vault is fully locked in Rust, any
  // mutating call would just error, so controls are rendered but inert.
  const hidden = hiddenMode ?? false;
  const [searchRaw, setSearchRaw] = useState("");
  const [showFavs, setShowFavs] = useState(false);
  const [sortBy, setSortBy] = useState<"title" | "updated" | "age">("title");
  const [showTypePicker, setShowTypePicker] = useState(false);
  const [viewMode, setViewMode] = useState<1 | 2 | 3 | 4>(1);
  const { isDark, toggleTheme } = useTheme();
  const { t } = useI18n();

  useEffect(() => {
    api.setTrayIcon(isDark ? "dark" : "light");
  }, [isDark]);

  const tierInfo = TIERS.find((t) => t.value === activeTier)!;

  // Parse the raw query string into structured filters (runs on every keystroke
  // but is microseconds, pure JS, no IPC).
  const filters = useMemo(() => parseQuery(searchRaw), [searchRaw]);

  const filtered = useMemo(
    () =>
      applyFilters(
        entries.filter((e) => !showFavs || e.favorite),
        filters,
      ).sort((a, b) => {
        if (a.pinned !== b.pinned) return a.pinned ? -1 : 1;
        if (sortBy === "title") return a.title.localeCompare(b.title);
        if (sortBy === "updated") return b.updated_at - a.updated_at;
        if (sortBy === "age") return b.password_age_days - a.password_age_days;
        return 0;
      }),
    [entries, showFavs, filters, sortBy],
  );

  const expiredCount = entries.filter(
    (e) => e.days_until_expiry !== null && e.days_until_expiry < 0,
  ).length;

  return (
    <div className="h-screen flex bg-vault-bg">
      {/* Sidebar */}
      <aside className="w-16 lg:w-52 shrink-0 border-e border-vault-border flex flex-col bg-vault-surface">
        {/* Logo */}
        <div className="p-3 lg:p-4 border-b border-vault-border flex items-center justify-center lg:justify-start gap-2.5 bg-gold-subtle">
          <LogoIcon className="w-8 h-8 object-contain" />
          <span className="hidden lg:inline text-sm font-semibold tracking-tight text-vault-accent">
            Mithrad
          </span>
        </div>

        {/* Tier tabs */}
        <nav className="p-2 lg:p-3 space-y-0.5">
          <p className="hidden lg:block text-vault-muted text-xs uppercase tracking-widest px-2 py-1.5">
            {t("Tiers")}
          </p>
          {TIERS.map((tier) => (
            <button
              key={tier.value}
              onClick={hidden ? undefined : () => onTierChange(tier.value)}
              title={t(tier.label)}
              aria-label={t(tier.label)}
              className={`w-full flex items-center justify-center lg:justify-start gap-3 px-2 lg:px-3 py-2.5 rounded-xl text-sm transition-all
 ${
   activeTier === tier.value
     ? "bg-vault-card border border-vault-border text-vault-text"
     : "text-vault-muted hover:text-vault-text hover:bg-vault-card/40"
 }`}
            >
              <span className={`w-2 h-2 rounded-full shrink-0 ${tier.dot}`} />
              <span className="hidden lg:inline">{t(tier.label)}</span>
              {activeTier === tier.value && (
                <span className="hidden lg:inline ms-auto text-xs text-vault-muted">
                  {entries.length}
                </span>
              )}
            </button>
          ))}
        </nav>

        {/* Alerts */}
        {expiredCount > 0 && (
          <div className="mx-2 lg:mx-3 space-y-1.5">
            {expiredCount > 0 && (
              <div
                title={t("{count} expired", { count: expiredCount })}
                className="flex items-center justify-center lg:justify-start gap-2 px-2 lg:px-3 py-2 rounded-xl bg-vault-warn/5 border border-vault-warn/20"
              >
                <IconAlertCircle className="w-3.5 h-3.5 text-vault-warn shrink-0" />
                <span className="hidden lg:inline text-xs text-vault-warn">
                  {t("{count} expired", { count: expiredCount })}
                </span>
              </div>
            )}
          </div>
        )}

        {/* Tools */}
        <nav className="p-2 lg:p-3 space-y-0.5 mt-1">
          <p className="hidden lg:block text-vault-muted text-xs uppercase tracking-widest px-2 py-1.5">
            {t("Tools")}
          </p>
          <SidebarBtn
            icon={<IconWand2 className="w-3.5 h-3.5" />}
            label={t("Generator")}
            onClick={hidden ? undefined : onGenerator}
          />
          <SidebarBtn
            icon={<IconBarChart2 className="w-3.5 h-3.5" />}
            label={t("Security Report")}
            onClick={hidden ? undefined : onReport}
          />
          <SidebarBtn
            icon={<IconUpload className="w-3.5 h-3.5" />}
            label={t("Import / Export")}
            onClick={hidden ? undefined : onImportExport}
          />
          <SidebarBtn
            icon={<IconSettings className="w-3.5 h-3.5" />}
            label={t("Settings")}
            onClick={hidden ? undefined : onSettings}
          />
          <SidebarBtn
            icon={<IconTrash2 className="w-3.5 h-3.5" />}
            label={t("Trash")}
            onClick={hidden ? undefined : onTrash}
            badge={trashCount > 0 ? trashCount : undefined}
            color="hover:text-vault-danger"
          />
        </nav>

        {/* Theme Switch */}
        <nav className="p-2 lg:p-3 space-y-0.5 mt-1">
          <p className="hidden lg:block text-vault-muted text-xs uppercase tracking-widest px-2 py-1.5">
            {t("Theme")}
          </p>
          <SidebarBtn
            icon={
              isDark ? (
                <IconSun className="w-3.5 h-3.5" />
              ) : (
                <IconMoon className="w-3.5 h-3.5" />
              )
            }
            label={isDark ? t("Light Mode") : t("Dark Mode")}
            onClick={toggleTheme}
            color="hover:text-vault-accent"
          />
        </nav>

        {/* Danger zone */}
        <div className="p-2 lg:p-3 mt-auto space-y-0.5 border-t border-vault-border">
          <SidebarBtn
            icon={<IconAlertTriangle className="w-3.5 h-3.5" />}
            label={t("Panic Wipe")}
            onClick={hidden ? undefined : onPanic}
            color="hover:text-vault-danger"
          />
          <SidebarBtn
            icon={<IconLock className="w-3.5 h-3.5" />}
            label={t("Lock")}
            onClick={onLock}
            color="hover:text-vault-text"
          />
        </div>
      </aside>

      {/* Main */}
      <main className="flex-1 flex flex-col min-w-0">
        {/* Topbar */}
        <header className="min-h-14 border-b border-vault-border flex flex-wrap items-center gap-2 px-3 sm:px-5 py-2 bg-vault-surface shrink-0">
          <div
            className={`flex items-center gap-2 font-medium text-sm shrink-0 ${tierInfo.accent}`}
          >
            <span className={`w-2 h-2 rounded-full ${tierInfo.dot}`} />
            {t("{tier} Tier", { tier: t(tierInfo.label) })}
          </div>

          {/* Favs toggle */}
          <button
            onClick={() => setShowFavs((v) => !v)}
            className={`flex items-center gap-1.5 px-3 py-1.5 rounded-xl border text-xs transition-all shrink-0
 ${
   showFavs
     ? "bg-vault-warn/10 border-vault-warn/30 text-vault-warn"
     : "bg-vault-surface border-vault-border text-vault-muted hover:text-vault-text"
 }`}
          >
            <IconStar className="w-3 h-3" /> {t("Favorites")}
          </button>

          {/* Advanced IconSearch */}
          <AdvancedSearch
            value={searchRaw}
            onChange={setSearchRaw}
            filters={filters}
            total={entries.length}
            matching={filtered.length}
          />

          {/* Sort */}
          <select
            value={sortBy}
            onChange={(e) => setSortBy(e.target.value as any)}
            className="bg-vault-card border border-vault-border text-vault-muted text-xs
 rounded-xl px-3 py-2 focus:outline-none focus:border-vault-accent/60 shrink-0"
          >
            <option value="title">{t("A-Z")}</option>
            <option value="updated">{t("Recent")}</option>
            <option value="age">{t("Oldest pw")}</option>
          </select>

          {/* View mode */}
          <select
            value={viewMode}
            onChange={(e) => setViewMode(Number(e.target.value) as any)}
            className="bg-vault-card border border-vault-border text-vault-muted text-xs
 rounded-xl px-3 py-2 focus:outline-none focus:border-vault-accent/60 shrink-0"
          >
            <option value={1}>{t("1 col")}</option>
            <option value={2}>{t("2 cols")}</option>
            <option value={3}>{t("3 cols")}</option>
            <option value={4}>{t("4 cols")}</option>
          </select>

          <button
            onClick={hidden ? undefined : () => setShowTypePicker(true)}
            className="ms-auto shrink-0 bg-theme-gradient hover:bg-theme-gradient/90 text-on-accent
 rounded-xl px-4 py-2 text-xs font-medium flex items-center gap-1.5"
          >
            <IconPlus className="w-3.5 h-3.5" /> {t("Add")}
          </button>
        </header>

        {/* Entry type picker modal */}
        {showTypePicker && (
          <NewEntryTypePicker
            onSelect={(kind) => {
              setShowTypePicker(false);
              onAddEntry(kind);
            }}
            onCancel={() => setShowTypePicker(false)}
          />
        )}

        {/* Entry list */}
        <div className="flex-1 overflow-y-auto p-3 sm:p-4">
          {loading && !tierAccessBlock && (
            <div className="flex items-center justify-center h-32">
              <span className="w-5 h-5 border-2 border-vault-muted border-t-[#d4b26a] rounded-full animate-spin" />
            </div>
          )}

          {tierAccessBlock && (
            <TierAccessBlockPanel
              block={tierAccessBlock}
              onSubmitPin={(pin) => onSubmitTierPin(activeTier, pin)}
            />
          )}

          {!loading && !tierAccessBlock && filtered.length === 0 && (
            <div className="flex flex-col items-center justify-center h-48 text-vault-muted gap-3">
              <IconKey className="w-8 h-8 opacity-30" />
              <p className="text-sm">
                {searchRaw || showFavs
                  ? t("No matches")
                  : t("No entries in this tier")}
              </p>
              {!searchRaw && !showFavs && !hidden && (
                <button
                  onClick={() => setShowTypePicker(true)}
                  className="text-xs text-vault-accent hover:underline"
                >
                  {t("Add the first one")}
                </button>
              )}
            </div>
          )}

          {!tierAccessBlock && (
            <GroupedEntryList
              entries={filtered}
              onSelect={onSelectEntry}
              onTogglePinned={hidden ? undefined : onTogglePinned}
              viewMode={viewMode}
            />
          )}
        </div>
      </main>
    </div>
  );
}

// Grouped entry list (folders first, then ungrouped)

function GroupedEntryList({
  entries,
  onSelect,
  onTogglePinned,
  viewMode,
}: {
  entries: EntrySummary[];
  onSelect: (e: EntrySummary) => void;
  onTogglePinned?: (id: string) => void;
  viewMode: 1 | 2 | 3 | 4;
}) {
  const { t } = useI18n();
  const gridCols =
    viewMode === 1
      ? "grid-cols-1"
      : viewMode === 2
        ? "grid-cols-1 sm:grid-cols-2"
        : viewMode === 3
          ? "grid-cols-1 sm:grid-cols-2 md:grid-cols-3"
          : "grid-cols-1 sm:grid-cols-2 md:grid-cols-3 lg:grid-cols-4";
  // Separate folder entries from regular entries
  const folders = entries.filter((e) => e.entry_kind === "folder");
  const regular = entries.filter((e) => e.entry_kind !== "folder");

  // If no folders, render flat list as before
  if (folders.length === 0) {
    return (
      <div className={`grid ${gridCols} gap-2`}>
        {regular.map((entry) => (
          <EntryCard
            key={entry.id}
            entry={entry}
            onClick={() => onSelect(entry)}
            onTogglePin={onTogglePinned}
          />
        ))}
      </div>
    );
  }

  // Pinned entries float above folders, otherwise grouping would bury them
  // inside whichever folder they happen to live in.
  const pinned = regular.filter((e) => e.pinned);
  const inFolders = regular.filter((e) => !e.pinned);

  // Group regular entries by their folder_id
  const byFolder = new Map<string, EntrySummary[]>();
  for (const folder of folders) byFolder.set(folder.id, []);
  const ungrouped: EntrySummary[] = [];

  for (const entry of inFolders) {
    if (entry.folder_id && byFolder.has(entry.folder_id)) {
      byFolder.get(entry.folder_id)!.push(entry);
    } else {
      ungrouped.push(entry);
    }
  }

  return (
    <div className="space-y-3">
      {pinned.length > 0 && (
        <div className="space-y-1">
          <p className="text-xs text-vault-accent px-2 pb-1 uppercase tracking-widest">
            {t("Pinned")}
          </p>
          <div className={`grid ${gridCols} gap-2`}>
            {pinned.map((entry) => (
              <EntryCard
                key={entry.id}
                entry={entry}
                onClick={() => onSelect(entry)}
                onTogglePin={onTogglePinned}
              />
            ))}
          </div>
        </div>
      )}

      {/* Folders with their entries */}
      {folders.map((folder) => (
        <FolderGroup
          key={folder.id}
          folder={folder}
          entries={byFolder.get(folder.id) ?? []}
          onSelect={onSelect}
          onTogglePin={onTogglePinned}
          defaultOpen={true}
        />
      ))}

      {/* Ungrouped entries */}
      {ungrouped.length > 0 && (
        <div className="space-y-1">
          {folders.length > 0 && (
            <p className="text-xs text-vault-muted px-2 pb-1 uppercase tracking-widest">
              {t("Unfiled")}
            </p>
          )}
          <div className={`grid ${gridCols} gap-2`}>
            {ungrouped.map((entry) => (
              <EntryCard
                key={entry.id}
                entry={entry}
                onClick={() => onSelect(entry)}
                onTogglePin={onTogglePinned}
              />
            ))}
          </div>
        </div>
      )}
    </div>
  );
}

function SidebarBtn({
  icon,
  label,
  onClick,
  color = "hover:text-vault-muted",
  badge,
}: {
  icon: React.ReactNode;
  label: string;
  onClick?: () => void;
  color?: string;
  badge?: number;
}) {
  return (
    <button
      onClick={onClick}
      title={label}
      aria-label={label}
      className={`w-full flex items-center justify-center lg:justify-start gap-2 px-2 lg:px-3 py-2 rounded-xl text-vault-muted ${color}
 text-xs transition-colors`}
    >
      {icon}
      <span className="hidden lg:inline flex-1 text-start">{label}</span>
      {badge !== undefined && badge > 0 && (
        <span
          className="hidden lg:inline bg-vault-danger/20 text-vault-danger border border-vault-danger/30
 rounded-full px-1.5 py-0.5 text-xs font-medium leading-none"
        >
          {badge}
        </span>
      )}
    </button>
  );
}
