// src/components/ThemeStudioPanel.tsx
// Theme Studio: browse the bundled theme pack, preview a theme live, tweak any
// token, save named themes, edit them and apply them.

import { useEffect, useMemo, useRef, useState, type CSSProperties } from "react";
import {
  IconCheck,
  IconDownload,
  IconEdit3,
  IconPalette,
  IconPlus,
  IconRefreshCw,
  IconSearch,
  IconTrash2,
  IconUpload,
} from "../lib/icons";
import { useI18n } from "../lib/i18n";
import {
  DARK_DEFAULTS,
  LIGHT_DEFAULTS,
  THEME_PRESETS,
  TOKEN_KEYS,
  applyActiveTheme,
  applyThemeTokens,
  clearActiveTheme,
  clearThemeTokens,
  importThemeFile,
  loadActiveTheme,
  loadSavedThemes,
  makeThemeId,
  saveSavedThemes,
  type ActiveTheme,
  type SavedTheme,
  type ThemePreset,
  type ThemeTokens,
} from "../lib/theme-studio";

type Filter = "all" | "dark" | "light";

const TOKEN_GROUPS: Array<{
  label: string;
  tokens: Array<{ key: keyof ThemeTokens; label: string; hint?: string }>;
}> = [
  {
    label: "Backgrounds",
    tokens: [
      { key: "--vault-bg", label: "Page background", hint: "Outermost background" },
      { key: "--vault-surface", label: "Panels", hint: "Header, sidebar, sheet" },
      { key: "--vault-card", label: "Cards and inputs", hint: "Entry cards, fields" },
      { key: "--vault-border", label: "Borders", hint: "Dividers and outlines" },
    ],
  },
  {
    label: "Text",
    tokens: [
      { key: "--vault-text", label: "Primary text" },
      { key: "--vault-muted", label: "Muted text", hint: "Labels and timestamps" },
      { key: "--vault-accent-contrast", label: "Text on accent", hint: "Primary button labels" },
    ],
  },
  {
    label: "Accent and status",
    tokens: [
      { key: "--vault-accent", label: "Accent" },
      { key: "--vault-accent2", label: "Accent shade" },
      { key: "--vault-danger", label: "Danger" },
      { key: "--vault-warn", label: "Warning" },
      { key: "--vault-ok", label: "Success" },
    ],
  },
  {
    label: "Tiers",
    tokens: [
      { key: "--vault-low", label: "Low tier" },
      { key: "--vault-mid", label: "Mid tier" },
      { key: "--vault-high", label: "High tier" },
    ],
  },
  {
    label: "Gradient",
    tokens: [
      { key: "--gradient-start", label: "Gradient start" },
      { key: "--gradient-end", label: "Gradient end" },
    ],
  },
];

function currentDefaults(): ThemeTokens {
  const dark = document.documentElement.classList.contains("dark");
  return { ...(dark ? DARK_DEFAULTS : LIGHT_DEFAULTS) };
}

function previewStyle(tokens: ThemeTokens): CSSProperties {
  const style: Record<string, string> = {};
  for (const key of TOKEN_KEYS) style[key] = tokens[key];
  return style as CSSProperties;
}

export default function ThemeStudioPanel() {
  const { t } = useI18n();
  const initial = useMemo(() => loadActiveTheme(), []);
  const [savedThemes, setSavedThemes] = useState<SavedTheme[]>(loadSavedThemes);
  const [active, setActive] = useState<ActiveTheme | null>(initial);
  const [draft, setDraft] = useState<ThemeTokens>(initial?.tokens ?? currentDefaults);
  const [draftName, setDraftName] = useState(initial?.name ?? "My theme");
  const [editingId, setEditingId] = useState<string | null>(null);
  const [filter, setFilter] = useState<Filter>("all");
  const [query, setQuery] = useState("");
  const [toast, setToast] = useState<string | null>(null);
  const [importError, setImportError] = useState<string | null>(null);
  const fileRef = useRef<HTMLInputElement>(null);

  // Whatever is currently persisted. Restored when the tab closes without an
  // explicit Apply, so browsing presets never silently replaces the theme.
  const persisted = useRef<ActiveTheme | null>(initial);

  useEffect(() => {
    applyThemeTokens(draft);
  }, [draft]);

  useEffect(() => {
    return () => {
      if (persisted.current) applyThemeTokens(persisted.current.tokens);
      else clearThemeTokens();
    };
  }, []);

  useEffect(() => {
    if (!toast) return;
    const id = setTimeout(() => setToast(null), 1800);
    return () => clearTimeout(id);
  }, [toast]);

  const setToken = (key: keyof ThemeTokens, value: string) =>
    setDraft((prev) => ({ ...prev, [key]: value }));

  const pickPreset = (preset: ThemePreset) => {
    setDraft({ ...preset.tokens });
    setDraftName(preset.name);
    setEditingId(null);
    setToast(t("Previewing {name}", { name: preset.name }));
  };

  const applyDraft = () => {
    const name = draftName.trim() || "Custom theme";
    const theme: ActiveTheme = {
      id: editingId ?? makeThemeId(name),
      name,
      tokens: { ...draft },
    };
    applyActiveTheme(theme);
    persisted.current = theme;
    setActive(theme);
    setToast(t("Applied {name}", { name }));
  };

  const saveDraft = (): SavedTheme => {
    const name = draftName.trim() || "Custom theme";
    const id = editingId ?? makeThemeId(name);
    const entry: SavedTheme = {
      id,
      name,
      tokens: { ...draft },
      updatedAt: Date.now(),
    };
    const existing = savedThemes.filter((s) => s.id !== id);
    const next = [entry, ...existing];
    setSavedThemes(next);
    saveSavedThemes(next);
    setEditingId(id);
    return entry;
  };

  const saveAndApply = () => {
    const entry = saveDraft();
    const theme: ActiveTheme = { id: entry.id, name: entry.name, tokens: entry.tokens };
    applyActiveTheme(theme);
    persisted.current = theme;
    setActive(theme);
    setToast(t("Saved and applied {name}", { name: entry.name }));
  };

  const editSaved = (theme: SavedTheme) => {
    setDraft({ ...theme.tokens });
    setDraftName(theme.name);
    setEditingId(theme.id);
    setToast(t("Editing {name}", { name: theme.name }));
  };

  const applySaved = (theme: SavedTheme) => {
    const activeTheme: ActiveTheme = { id: theme.id, name: theme.name, tokens: theme.tokens };
    applyActiveTheme(activeTheme);
    persisted.current = activeTheme;
    setActive(activeTheme);
    setDraft({ ...theme.tokens });
    setDraftName(theme.name);
    setEditingId(theme.id);
    setToast(t("Applied {name}", { name: theme.name }));
  };

  const deleteSaved = (theme: SavedTheme) => {
    const next = savedThemes.filter((s) => s.id !== theme.id);
    setSavedThemes(next);
    saveSavedThemes(next);
    if (editingId === theme.id) setEditingId(null);
    if (active?.id === theme.id) {
      clearActiveTheme();
      setActive(null);
      persisted.current = null;
    }
  };

  const resetToAppDefault = () => {
    clearActiveTheme();
    persisted.current = null;
    setActive(null);
    setEditingId(null);
    setDraftName("App default");
    setDraft(currentDefaults());
    setToast(t("Back to the app default theme"));
  };

  const exportTheme = () => {
    const name = draftName.trim() || "Custom theme";
    const blob = new Blob([JSON.stringify({ name, tokens: draft }, null, 2)], {
      type: "application/json",
    });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = `${makeThemeId(name)}.json`;
    document.body.appendChild(a);
    a.click();
    document.body.removeChild(a);
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  };

  const importFile = (file: File) => {
    const reader = new FileReader();
    reader.onload = () => {
      try {
        const parsed = importThemeFile(JSON.parse(reader.result as string));
        setDraft(parsed.tokens);
        setDraftName(parsed.name);
        setEditingId(null);
        setImportError(null);
        setToast(t("Imported {name}", { name: parsed.name }));
      } catch (e) {
        setImportError(String((e as Error).message ?? e));
      }
    };
    reader.readAsText(file);
  };

  const visiblePresets = THEME_PRESETS.filter((preset) => {
    const modeOk = filter === "all" || preset.mode === filter;
    const q = query.trim().toLowerCase();
    const queryOk =
      !q || preset.name.toLowerCase().includes(q) || preset.family.toLowerCase().includes(q);
    return modeOk && queryOk;
  });

  return (
    <div className="space-y-4 fade-in">
      {toast && (
        <div className="sticky top-0 z-10 flex items-center gap-2 text-xs text-vault-ok bg-vault-ok/10 border border-vault-ok/30 rounded-xl px-3 py-2">
          <IconCheck className="w-3.5 h-3.5" /> {toast}
        </div>
      )}

      {importError && (
        <div className="flex items-center gap-2 text-xs text-vault-danger bg-vault-danger/10 border border-vault-danger/30 rounded-xl px-3 py-2">
          {t("That file could not be read as a theme")}: {importError}
          <button onClick={() => setImportError(null)} className="ms-auto underline">
            {t("Dismiss")}
          </button>
        </div>
      )}

      {/* Gallery */}
      <section className="bg-vault-surface border border-vault-border rounded-2xl overflow-hidden">
        <div className="px-4 py-3 border-b border-vault-border space-y-3">
          <div className="flex items-center justify-between gap-2">
            <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest flex items-center gap-2">
              <IconPalette className="w-3.5 h-3.5" /> {t("Theme pack")}
            </p>
            <span className="text-xs text-vault-muted">
              {t("{n} themes", { n: THEME_PRESETS.length })}
            </span>
          </div>
          <div className="flex items-center gap-2">
            <div className="relative flex-1">
              <IconSearch className="w-3.5 h-3.5 text-vault-muted absolute start-3 top-1/2 -translate-y-1/2" />
              <input
                value={query}
                onChange={(e) => setQuery(e.target.value)}
                placeholder={t("Search themes")}
                className="w-full bg-vault-card border border-vault-border rounded-xl ps-9 pe-3 py-2 text-xs text-vault-text placeholder:text-vault-muted focus:border-vault-accent focus:outline-none"
              />
            </div>
            <div className="flex items-center gap-1 bg-vault-card border border-vault-border rounded-xl p-1">
              {(["all", "dark", "light"] as const).map((mode) => (
                <button
                  key={mode}
                  onClick={() => setFilter(mode)}
                  className={`px-2.5 py-1 rounded-lg text-xs capitalize transition-colors ${
                    filter === mode
                      ? "bg-vault-accent/15 text-vault-accent"
                      : "text-vault-muted hover:text-vault-text"
                  }`}
                >
                  {mode === "all" ? t("All") : mode === "dark" ? t("Dark") : t("Light")}
                </button>
              ))}
            </div>
          </div>
        </div>

        <div className="p-3 grid grid-cols-2 sm:grid-cols-3 gap-2 max-h-80 overflow-y-auto">
          {visiblePresets.map((preset) => (
            <button
              key={preset.id}
              onClick={() => pickPreset(preset)}
              className={`group text-start rounded-xl border overflow-hidden transition-all hover:-translate-y-0.5 ${
                active?.id === preset.id
                  ? "border-vault-accent ring-1 ring-vault-accent/40"
                  : "border-vault-border hover:border-vault-accent/50"
              }`}
            >
              <div
                className="h-16 p-2 relative"
                style={{ background: preset.tokens["--vault-bg"] }}
              >
                <div
                  className="absolute inset-x-2 top-2 h-3 rounded-md flex items-center gap-1 px-1.5"
                  style={{ background: preset.tokens["--vault-surface"] }}
                >
                  <span
                    className="w-1.5 h-1.5 rounded-full"
                    style={{ background: preset.tokens["--vault-accent"] }}
                  />
                  <span
                    className="w-1.5 h-1.5 rounded-full"
                    style={{ background: preset.tokens["--vault-danger"] }}
                  />
                  <span
                    className="w-1.5 h-1.5 rounded-full"
                    style={{ background: preset.tokens["--vault-ok"] }}
                  />
                </div>
                <div
                  className="absolute inset-x-2 bottom-2 h-6 rounded-md flex items-center justify-between px-2"
                  style={{
                    background: preset.tokens["--vault-card"],
                    border: `1px solid ${preset.tokens["--vault-border"]}`,
                  }}
                >
                  <span
                    className="text-[10px] font-medium"
                    style={{ color: preset.tokens["--vault-text"] }}
                  >
                    Aa
                  </span>
                  <span
                    className="text-[9px] px-1.5 py-0.5 rounded"
                    style={{
                      background: preset.tokens["--vault-accent"],
                      color: preset.tokens["--vault-accent-contrast"],
                    }}
                  >
                    {t("Save")}
                  </span>
                </div>
              </div>
              <div className="px-2.5 py-2 bg-vault-surface">
                <p className="text-xs text-vault-text truncate">{preset.name}</p>
                <p className="text-[10px] text-vault-muted capitalize">
                  {preset.mode === "dark" ? t("Dark") : t("Light")}
                </p>
              </div>
            </button>
          ))}
          {visiblePresets.length === 0 && (
            <p className="col-span-full text-xs text-vault-muted p-3">
              {t("No theme matches that search")}
            </p>
          )}
        </div>
        <div className="px-4 py-2.5 border-t border-vault-border text-[11px] text-vault-muted flex items-center justify-between gap-2">
          <span>{t("Presets come from the mh3nj VS Code theme pack")}</span>
          <button onClick={() => fileRef.current?.click()} className="text-vault-accent hover:underline">
            {t("Import a VS Code theme file")}
          </button>
          <input
            ref={fileRef}
            type="file"
            accept=".json,application/json"
            className="hidden"
            onChange={(e) => {
              const file = e.target.files?.[0];
              if (file) importFile(file);
              e.target.value = "";
            }}
          />
        </div>
      </section>

      {/* Draft actions */}
      <section className="bg-vault-surface border border-vault-border rounded-2xl p-4 space-y-3">
        <div className="flex items-center gap-2">
          <input
            value={draftName}
            onChange={(e) => setDraftName(e.target.value)}
            placeholder={t("Theme name")}
            className="flex-1 min-w-0 bg-vault-card border border-vault-border rounded-xl px-3 py-2 text-sm text-vault-text focus:border-vault-accent focus:outline-none"
          />
          {editingId && (
            <span className="text-[10px] uppercase tracking-widest text-vault-accent border border-vault-accent/30 rounded-md px-1.5 py-0.5">
              {t("Editing")}
            </span>
          )}
        </div>
        <div className="grid grid-cols-2 gap-2">
          <button
            onClick={applyDraft}
            className="flex items-center justify-center gap-1.5 rounded-xl py-2 text-xs font-medium text-on-accent bg-vault-accent hover:bg-vault-accent/90 transition-colors"
          >
            <IconCheck className="w-3.5 h-3.5" /> {t("Apply")}
          </button>
          <button
            onClick={saveAndApply}
            className="flex items-center justify-center gap-1.5 rounded-xl py-2 text-xs font-medium text-on-accent bg-vault-accent hover:bg-vault-accent/90 transition-colors"
          >
            <IconPlus className="w-3.5 h-3.5" /> {t("Save and apply")}
          </button>
          <button
            onClick={() => {
              saveDraft();
              setToast(t("Saved {name}", { name: draftName || "Custom theme" }));
            }}
            className="flex items-center justify-center gap-1.5 rounded-xl py-2 text-xs border border-vault-border text-vault-text hover:border-vault-accent/50 transition-colors"
          >
            {t("Save")}
          </button>
          <button
            onClick={resetToAppDefault}
            className="flex items-center justify-center gap-1.5 rounded-xl py-2 text-xs border border-vault-border text-vault-muted hover:text-vault-text transition-colors"
          >
            <IconRefreshCw className="w-3.5 h-3.5" /> {t("App default")}
          </button>
        </div>
        <div className="flex items-center justify-between gap-2 text-[11px] text-vault-muted">
          <span>
            {active ? t("Active: {name}", { name: active.name }) : t("Active: app default")}
          </span>
          <div className="flex items-center gap-3">
            <button onClick={exportTheme} className="flex items-center gap-1 hover:text-vault-text">
              <IconDownload className="w-3 h-3" /> {t("Export")}
            </button>
            <button onClick={() => fileRef.current?.click()} className="flex items-center gap-1 hover:text-vault-text">
              <IconUpload className="w-3 h-3" /> {t("Import")}
            </button>
          </div>
        </div>
        <p className="text-[11px] text-vault-muted">
          {t("Changes preview instantly. Only Apply or Save and apply keeps them after you leave this tab.")}
        </p>
      </section>

      {/* Preview box */}
      <section className="bg-vault-surface border border-vault-border rounded-2xl p-4 space-y-2">
        <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest">
          {t("Preview")}
        </p>
        <div
          className="rounded-xl overflow-hidden border"
          style={{ ...previewStyle(draft), borderColor: draft["--vault-border"] }}
        >
          <div className="flex h-44 text-vault-text" style={{ background: draft["--vault-bg"] }}>
            <div
              className="w-24 shrink-0 p-2 flex flex-col gap-2"
              style={{ background: draft["--vault-surface"], borderInlineEnd: `1px solid ${draft["--vault-border"]}` }}
            >
              <div className="flex items-center gap-1.5">
                <span className="w-3 h-3 rounded" style={{ background: draft["--vault-accent"] }} />
                <span className="text-[10px] font-semibold">{t("Vault")}</span>
              </div>
              {[0, 1, 2].map((i) => (
                <div
                  key={i}
                  className="h-4 rounded-md text-[8px] flex items-center px-1.5"
                  style={{
                    background: i === 0 ? `${draft["--vault-accent"]}22` : draft["--vault-card"],
                    color: i === 0 ? draft["--vault-accent"] : draft["--vault-muted"],
                  }}
                >
                  {i === 0 ? t("All items") : i === 1 ? t("Favorites") : t("Trash")}
                </div>
              ))}
              <div className="mt-auto flex items-center gap-1">
                <span className="w-2 h-2 rounded-full" style={{ background: draft["--vault-low"] }} />
                <span className="w-2 h-2 rounded-full" style={{ background: draft["--vault-mid"] }} />
                <span className="w-2 h-2 rounded-full" style={{ background: draft["--vault-high"] }} />
              </div>
            </div>
            <div className="flex-1 min-w-0 p-3 space-y-2">
              <div
                className="h-6 rounded-lg px-2 flex items-center text-[9px]"
                style={{
                  background: draft["--vault-card"],
                  border: `1px solid ${draft["--vault-border"]}`,
                  color: draft["--vault-muted"],
                }}
              >
                {t("Search entries")}
              </div>
              <div
                className="rounded-lg p-2 space-y-1.5"
                style={{ background: draft["--vault-surface"], border: `1px solid ${draft["--vault-border"]}` }}
              >
                <div className="flex items-center justify-between">
                  <span className="text-[10px] font-medium">GitHub</span>
                  <span
                    className="text-[8px] px-1 rounded"
                    style={{ background: draft["--vault-accent"], color: draft["--vault-accent-contrast"] }}
                  >
                    2FA
                  </span>
                </div>
                <p className="text-[9px]" style={{ color: draft["--vault-muted"] }}>
                  mohsen@example.com
                </p>
                <div className="flex gap-1">
                  <span className="text-[8px]" style={{ color: draft["--vault-ok"] }}>
                    {t("Strong password")}
                  </span>
                  <span className="text-[8px]" style={{ color: draft["--vault-warn"] }}>
                    {t("Expiring soon")}
                  </span>
                </div>
              </div>
              <div className="flex gap-1.5">
                <span
                  className="text-[9px] px-2 py-1 rounded-md font-medium"
                  style={{ background: draft["--vault-accent"], color: draft["--vault-accent-contrast"] }}
                >
                  {t("Open")}
                </span>
                <span
                  className="text-[9px] px-2 py-1 rounded-md"
                  style={{ border: `1px solid ${draft["--vault-border"]}`, color: draft["--vault-text"] }}
                >
                  {t("Copy password")}
                </span>
              </div>
            </div>
          </div>
        </div>
      </section>

      {/* Font size */}
      <section className="bg-vault-surface border border-vault-border rounded-2xl p-4 space-y-3">
        <div className="flex items-center justify-between">
          <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest">
            {t("Base text size")}
          </p>
          <span className="text-xs font-mono text-vault-accent">
            {parseInt(draft["--font-size-base"]) || 14}px
          </span>
        </div>
        <input
          type="range"
          min={11}
          max={18}
          step={1}
          value={parseInt(draft["--font-size-base"]) || 14}
          onChange={(e) => setToken("--font-size-base", `${e.target.value}px`)}
          className="w-full accent-vault-accent"
        />
      </section>

      {/* Token editors */}
      {TOKEN_GROUPS.map((group) => (
        <section
          key={group.label}
          className="bg-vault-surface border border-vault-border rounded-2xl overflow-hidden"
        >
          <div className="px-4 py-2.5 border-b border-vault-border">
            <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest">
              {t(group.label)}
            </p>
          </div>
          <div className="divide-y divide-vault-border">
            {group.tokens.map(({ key, label, hint }) => {
              const value = draft[key];
              return (
                <div key={key} className="flex items-center gap-3 px-4 py-2.5">
                  <label
                    className="relative w-8 h-8 rounded-lg border-2 border-vault-border overflow-hidden shrink-0 cursor-pointer hover:border-vault-accent transition-colors"
                    title={t("Pick a colour")}
                  >
                    <span className="absolute inset-0" style={{ background: value }} />
                    <input
                      type="color"
                      value={value.startsWith("#") ? value.slice(0, 7) : "#000000"}
                      onChange={(e) => setToken(key, e.target.value)}
                      className="opacity-0 absolute inset-0 w-full h-full cursor-pointer"
                    />
                  </label>
                  <div className="flex-1 min-w-0">
                    <p className="text-sm text-vault-text">{t(label)}</p>
                    {hint && <p className="text-[11px] text-vault-muted">{t(hint)}</p>}
                  </div>
                  <input
                    value={value}
                    onChange={(e) => {
                      const v = e.target.value.trim();
                      if (/^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(v)) {
                        setToken(key, v);
                      }
                    }}
                    className="w-24 font-mono text-xs bg-vault-card border border-vault-border rounded-lg px-2 py-1.5 text-vault-text text-end focus:border-vault-accent focus:outline-none"
                    spellCheck={false}
                  />
                </div>
              );
            })}
          </div>
        </section>
      ))}

      {/* Saved themes */}
      <section className="bg-vault-surface border border-vault-border rounded-2xl overflow-hidden">
        <div className="px-4 py-2.5 border-b border-vault-border flex items-center justify-between">
          <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest">
            {t("Saved themes")}
          </p>
          <span className="text-xs text-vault-muted">{savedThemes.length}</span>
        </div>
        {savedThemes.length === 0 ? (
          <p className="px-4 py-4 text-xs text-vault-muted">
            {t("Nothing saved yet. Tune the colours above and press Save.")}
          </p>
        ) : (
          <div className="divide-y divide-vault-border">
            {savedThemes.map((theme) => (
              <div key={theme.id} className="flex items-center gap-3 px-4 py-3">
                <div className="flex items-center gap-1 shrink-0">
                  {[
                    theme.tokens["--vault-bg"],
                    theme.tokens["--vault-surface"],
                    theme.tokens["--vault-accent"],
                    theme.tokens["--vault-text"],
                  ].map((c, i) => (
                    <span
                      key={i}
                      className="w-3 h-3 rounded-full border border-vault-border"
                      style={{ background: c }}
                    />
                  ))}
                </div>
                <div className="flex-1 min-w-0">
                  <p className="text-sm text-vault-text truncate">{theme.name}</p>
                  <p className="text-[11px] text-vault-muted">
                    {active?.id === theme.id ? t("Active") : new Date(theme.updatedAt).toLocaleDateString()}
                  </p>
                </div>
                <button
                  onClick={() => applySaved(theme)}
                  title={t("Apply")}
                  className="text-vault-muted hover:text-vault-ok transition-colors"
                >
                  <IconCheck className="w-4 h-4" />
                </button>
                <button
                  onClick={() => editSaved(theme)}
                  title={t("Edit")}
                  className="text-vault-muted hover:text-vault-text transition-colors"
                >
                  <IconEdit3 className="w-4 h-4" />
                </button>
                <button
                  onClick={() => deleteSaved(theme)}
                  title={t("Delete")}
                  className="text-vault-muted hover:text-vault-danger transition-colors"
                >
                  <IconTrash2 className="w-4 h-4" />
                </button>
              </div>
            ))}
          </div>
        )}
      </section>
    </div>
  );
}
