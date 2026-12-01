// src/hooks/useTheme.ts
// Theme management supporting: light, dark, system-follow, and future custom themes.
// The active theme is persisted in localStorage (key: "mithrad_theme").
//
// F2 / "Cycle Theme" cycles through the list in order.
// "system" follows the OS prefers-color-scheme media query in real time.

import { useEffect, useState, useCallback } from "react";
import { clearActiveTheme } from "../lib/theme-studio";

export type ThemeName = "light" | "dark" | "system";

// The ordered list of built-in themes to cycle through with F2.
const BUILT_IN_THEMES: ThemeName[] = ["light", "dark", "system"];
const STORAGE_KEY = "mithrad_theme";

function resolveTheme(theme: ThemeName): "light" | "dark" {
  if (theme === "system") {
    return window.matchMedia("(prefers-color-scheme: dark)").matches
      ? "dark"
      : "light";
  }
  return theme;
}

function applyTheme(resolved: "light" | "dark") {
  const root = document.documentElement;
  if (resolved === "dark") {
    root.classList.add("dark");
  } else {
    root.classList.remove("dark");
  }
}

function readStoredTheme(): ThemeName {
  const v = localStorage.getItem(STORAGE_KEY) as ThemeName | null;
  if (v === "light" || v === "dark" || v === "system") return v;
  return "system";
}

export function useTheme() {
  const [currentThemeName, setCurrentThemeName] =
    useState<ThemeName>(readStoredTheme);

  // Apply theme + track system preference changes when theme === 'system'
  useEffect(() => {
    const resolved = resolveTheme(currentThemeName);
    applyTheme(resolved);
    localStorage.setItem(STORAGE_KEY, currentThemeName);

    if (currentThemeName !== "system") return;

    const mq = window.matchMedia("(prefers-color-scheme: dark)");
    const onChange = () => applyTheme(resolveTheme("system"));
    mq.addEventListener("change", onChange);
    return () => mq.removeEventListener("change", onChange);
  }, [currentThemeName]);

  const isDark = resolveTheme(currentThemeName) === "dark";

  const toggleTheme = useCallback(() => {
    // Simple light ↔ dark toggle (sidebar button)
    clearActiveTheme();
    setCurrentThemeName((prev) => {
      const resolved = resolveTheme(prev);
      return resolved === "dark" ? "light" : "dark";
    });
  }, []);

  const cycleTheme = useCallback(() => {
    clearActiveTheme();
    setCurrentThemeName((prev) => {
      const idx = BUILT_IN_THEMES.indexOf(prev);
      return BUILT_IN_THEMES[(idx + 1) % BUILT_IN_THEMES.length];
    });
  }, []);

  const setTheme = useCallback((name: ThemeName) => {
    clearActiveTheme();
    setCurrentThemeName(name);
  }, []);

  return {
    currentThemeName,
    isDark,
    toggleTheme,
    cycleTheme,
    setTheme,
    themes: BUILT_IN_THEMES,
  };
}
