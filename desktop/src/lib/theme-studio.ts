// src/lib/theme-studio.ts
// Shared theme plumbing for the Theme Studio. All colours are CSS variables
// declared in index.css; a theme is just a set of overrides applied inline on
// :root, so switching is instant and needs no rebuild.

import { THEME_PRESETS, type ThemePreset } from "./themes/vscode-presets";

export interface ThemeTokens {
  "--vault-bg": string;
  "--vault-surface": string;
  "--vault-card": string;
  "--vault-border": string;
  "--vault-text": string;
  "--vault-muted": string;
  "--vault-accent": string;
  "--vault-accent2": string;
  "--vault-danger": string;
  "--vault-warn": string;
  "--vault-ok": string;
  "--vault-low": string;
  "--vault-mid": string;
  "--vault-high": string;
  "--vault-accent-contrast": string;
  "--gradient-start": string;
  "--gradient-end": string;
  "--font-size-base": string;
}

export interface SavedTheme {
  id: string;
  name: string;
  tokens: ThemeTokens;
  updatedAt: number;
}

export interface ActiveTheme {
  id: string;
  name: string;
  tokens: ThemeTokens;
}

export const TOKEN_KEYS: Array<keyof ThemeTokens> = [
  "--vault-bg",
  "--vault-surface",
  "--vault-card",
  "--vault-border",
  "--vault-text",
  "--vault-muted",
  "--vault-accent",
  "--vault-accent2",
  "--vault-danger",
  "--vault-warn",
  "--vault-ok",
  "--vault-low",
  "--vault-mid",
  "--vault-high",
  "--vault-accent-contrast",
  "--gradient-start",
  "--gradient-end",
  "--font-size-base",
];

export const DARK_DEFAULTS: ThemeTokens = {
  "--vault-bg": "#0a0a0a",
  "--vault-surface": "#121212",
  "--vault-card": "#1c1c1c",
  "--vault-border": "#2a2a2a",
  "--vault-text": "#f5f0e6",
  "--vault-muted": "#9a8c6f",
  "--vault-accent": "#d4b26a",
  "--vault-accent2": "#8b6a2f",
  "--vault-danger": "#ff4444",
  "--vault-warn": "#ff9900",
  "--vault-ok": "#00c896",
  "--vault-low": "#4ade80",
  "--vault-mid": "#facc15",
  "--vault-high": "#f87171",
  "--vault-accent-contrast": "#141210",
  "--gradient-start": "#8b6a2f",
  "--gradient-end": "#d4b26a",
  "--font-size-base": "14px",
};

export const LIGHT_DEFAULTS: ThemeTokens = {
  "--vault-bg": "#f8f9fa",
  "--vault-surface": "#ffffff",
  "--vault-card": "#f1f3f5",
  "--vault-border": "#e9ecef",
  "--vault-text": "#212529",
  "--vault-muted": "#6c757d",
  "--vault-accent": "#a07830",
  "--vault-accent2": "#7a5820",
  "--vault-danger": "#dc3545",
  "--vault-warn": "#e67e00",
  "--vault-ok": "#00a878",
  "--vault-low": "#2db86c",
  "--vault-mid": "#d4a800",
  "--vault-high": "#e04040",
  "--vault-accent-contrast": "#ffffff",
  "--gradient-start": "#6a0dad",
  "--gradient-end": "#d1005d",
  "--font-size-base": "14px",
};

export { THEME_PRESETS };
export type { ThemePreset };

const SAVED_KEY = "mithrad_theme_studio_saved";
const ACTIVE_KEY = "mithrad_theme_studio_active";
// Keys written by the first version of the theme editor. Read once so people
// who already saved a theme do not lose it.
const LEGACY_SAVED_KEY = "mithrad_custom_themes";

function readJson<T>(key: string, fallback: T): T {
  try {
    const raw = localStorage.getItem(key);
    return raw ? (JSON.parse(raw) as T) : fallback;
  } catch {
    return fallback;
  }
}

export function loadSavedThemes(): SavedTheme[] {
  const list = readJson<SavedTheme[]>(SAVED_KEY, []);
  if (list.length > 0) return list;

  const legacy = readJson<Array<{ name: string; tokens: ThemeTokens }>>(
    LEGACY_SAVED_KEY,
    [],
  );
  if (legacy.length === 0) return [];
  return legacy.map((t, i) => ({
    id: `legacy-${i}`,
    name: t.name,
    tokens: normalizeTokens(t.tokens),
    updatedAt: Date.now(),
  }));
}

export function saveSavedThemes(themes: SavedTheme[]) {
  localStorage.setItem(SAVED_KEY, JSON.stringify(themes));
}

export function loadActiveTheme(): ActiveTheme | null {
  const active = readJson<ActiveTheme | null>(ACTIVE_KEY, null);
  if (!active?.tokens) return null;
  return { ...active, tokens: normalizeTokens(active.tokens) };
}

export function applyThemeTokens(tokens: ThemeTokens) {
  const root = document.documentElement;
  for (const key of TOKEN_KEYS) {
    const value = tokens[key];
    if (value) root.style.setProperty(key, value);
  }
  root.style.colorScheme = isDarkTheme(tokens) ? "dark" : "light";
}

export function clearThemeTokens() {
  const root = document.documentElement;
  for (const key of TOKEN_KEYS) {
    if (key === "--font-size-base") continue;
    root.style.removeProperty(key);
  }
  root.style.removeProperty("color-scheme");
}

export function applyActiveTheme(theme: ActiveTheme) {
  applyThemeTokens(theme.tokens);
  localStorage.setItem(ACTIVE_KEY, JSON.stringify(theme));
}

export function clearActiveTheme() {
  localStorage.removeItem(ACTIVE_KEY);
  clearThemeTokens();
}

export function restoreActiveTheme() {
  const active = loadActiveTheme();
  if (active) applyThemeTokens(active.tokens);
}

export function normalizeTokens(tokens: Partial<ThemeTokens>): ThemeTokens {
  const base = isDarkTheme({
    ...DARK_DEFAULTS,
    ...tokens,
  } as ThemeTokens)
    ? DARK_DEFAULTS
    : LIGHT_DEFAULTS;
  const merged = { ...base, ...tokens } as ThemeTokens;
  if (!merged["--vault-accent-contrast"]) {
    merged["--vault-accent-contrast"] = pickContrast(merged["--vault-accent"]);
  }
  return merged;
}

export function isDarkTheme(tokens: ThemeTokens): boolean {
  const hex = tokens["--vault-bg"] ?? "#000000";
  const m = hex.replace("#", "");
  if (m.length < 6) return true;
  const r = parseInt(m.slice(0, 2), 16) / 255;
  const g = parseInt(m.slice(2, 4), 16) / 255;
  const b = parseInt(m.slice(4, 6), 16) / 255;
  return 0.2126 * r + 0.7152 * g + 0.0722 * b < 0.5;
}

function pickContrast(accent: string): string {
  const m = accent.replace("#", "");
  if (m.length < 6) return "#ffffff";
  const [r, g, b] = [0, 2, 4].map((i) => parseInt(m.slice(i, i + 2), 16));
  const lum = (v: number) => {
    const s = v / 255;
    return s <= 0.03928 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4;
  };
  const L = 0.2126 * lum(r) + 0.7152 * lum(g) + 0.0722 * lum(b);
  const white = 1.05 / (L + 0.05);
  const black = (L + 0.05) / 0.05;
  return black > white ? "#141210" : "#ffffff";
}

// Converts a VS Code colour theme (or a Mithrad export) into UI tokens, so the
// studio can import any theme file the user has on disk.
export function importThemeFile(raw: unknown): {
  name: string;
  tokens: ThemeTokens;
} {
  if (!raw || typeof raw !== "object") throw new Error("Not a theme file");
  const data = raw as Record<string, any>;

  if (data.tokens && typeof data.tokens === "object") {
    return {
      name: typeof data.name === "string" ? data.name : "Imported theme",
      tokens: normalizeTokens(data.tokens),
    };
  }

  if (!data.colors || typeof data.colors !== "object") {
    throw new Error("No VS Code colour map found in this file");
  }

  const colors = data.colors as Record<string, string>;
  const dark =
    data.type === "light"
      ? false
      : data.type === "dark"
        ? true
        : luminance(colors["editor.background"] ?? "#000000") < 0.5;
  const bg = solid(colors["editor.background"], dark ? DARK_DEFAULTS["--vault-bg"] : LIGHT_DEFAULTS["--vault-bg"]);
  const text = solid(colors["foreground"] ?? colors["editor.foreground"], dark ? "#f5f0e6" : "#212529");
  const accent = solid(
    colors["textLink.foreground"] ?? colors["button.background"] ?? colors["activityBarBadge.background"],
    dark ? DARK_DEFAULTS["--vault-accent"] : LIGHT_DEFAULTS["--vault-accent"],
  );

  const tokens = normalizeTokens({
    "--vault-bg": bg,
    "--vault-surface": solid(colors["sideBar.background"] ?? colors["editorWidget.background"], mix(bg, text, 0.04)),
    "--vault-card": solid(colors["input.background"] ?? colors["dropdown.background"], mix(bg, text, 0.07)),
    "--vault-border": solid(
      colors["sideBar.border"] ?? colors["panel.border"] ?? colors["editorGroup.border"],
      mix(bg, text, 0.12),
    ),
    "--vault-text": text,
    "--vault-muted": mix(text, bg, 0.42),
    "--vault-accent": accent,
    "--vault-accent2": mix(accent, bg, 0.45),
    "--vault-danger": solid(colors["errorForeground"] ?? colors["editorError.foreground"] ?? colors["charts.red"], "#dc3545"),
    "--vault-warn": solid(colors["editorWarning.foreground"] ?? colors["charts.orange"] ?? colors["charts.yellow"], "#e67e00"),
    "--vault-ok": solid(colors["charts.green"], "#00a878"),
    "--vault-low": solid(colors["charts.green"], "#2db86c"),
    "--vault-mid": solid(colors["charts.yellow"], "#d4a800"),
    "--vault-high": solid(colors["charts.red"], "#e04040"),
    "--vault-accent-contrast": pickContrast(accent),
    "--gradient-start": mix(accent, bg, 0.45),
    "--gradient-end": accent,
    "--font-size-base": "14px",
  });

  return {
    name: typeof data.name === "string" ? data.name : "Imported theme",
    tokens,
  };
}

function solid(value: unknown, fallback: string): string {
  if (typeof value !== "string") return fallback;
  const h = value.trim();
  if (!/^#[0-9a-fA-F]{6,8}$/.test(h)) return fallback;
  return h.length === 9 ? h.slice(0, 7).toLowerCase() : h.toLowerCase();
}

function luminance(hex: string): number {
  const h = solid(hex, "#000000").replace("#", "");
  const [r, g, b] = [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16) / 255);
  const f = (v: number) => (v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4);
  return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b);
}

function mix(a: string, b: string, ratio: number): string {
  const parse = (v: string) => solid(v, "#000000").replace("#", "").match(/.{2}/g)!.map((x) => parseInt(x, 16));
  const [x, y] = [parse(a), parse(b)];
  const out = x.map((v, i) => Math.round(v + (y[i] - v) * ratio));
  return "#" + out.map((v) => Math.max(0, Math.min(255, v)).toString(16).padStart(2, "0")).join("");
}

export function makeThemeId(name: string): string {
  return `custom-${name.trim().toLowerCase().replace(/[^a-z0-9]+/g, "-")}`;
}
