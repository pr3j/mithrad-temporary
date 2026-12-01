// src/lib/i18n.tsx
// English source strings double as dictionary keys, so a missing translation
// falls back to readable English instead of a raw key.

import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useState,
  type ReactNode,
} from "react";
import { fa } from "./i18n/fa";
import { de } from "./i18n/de";

export type Lang = "en" | "fa" | "de";

const STORAGE_KEY = "mithrad_language";

export const LANGUAGES: Array<{ id: Lang; label: string; native: string }> = [
  { id: "en", label: "English", native: "English" },
  { id: "fa", label: "Persian", native: "فارسی" },
  { id: "de", label: "German", native: "Deutsch" },
];

const DICTS: Record<Exclude<Lang, "en">, Record<string, string>> = { fa, de };

export function readStoredLang(): Lang {
  const stored = localStorage.getItem(STORAGE_KEY);
  return stored === "fa" || stored === "de" || stored === "en" ? stored : "en";
}

export function applyLangToDocument(lang: Lang) {
  const root = document.documentElement;
  root.lang = lang;
  root.dir = lang === "fa" ? "rtl" : "ltr";
  root.dataset.lang = lang;
}

interface I18nValue {
  lang: Lang;
  setLang: (lang: Lang) => void;
  t: (en: string, vars?: Record<string, string | number>) => string;
  isRTL: boolean;
}

const I18nContext = createContext<I18nValue | null>(null);

export function I18nProvider({ children }: { children: ReactNode }) {
  const [lang, setLangState] = useState<Lang>(readStoredLang);

  useEffect(() => {
    applyLangToDocument(lang);
    localStorage.setItem(STORAGE_KEY, lang);
  }, [lang]);

  const setLang = useCallback((next: Lang) => setLangState(next), []);

  const t = useCallback(
    (en: string, vars?: Record<string, string | number>) => {
      let out = en;
      if (lang !== "en") {
        out = DICTS[lang][en] ?? en;
      }
      if (vars) {
        for (const [key, value] of Object.entries(vars)) {
          out = out.replaceAll(`{${key}}`, String(value));
        }
      }
      return out;
    },
    [lang],
  );

  const value = useMemo<I18nValue>(
    () => ({ lang, setLang, t, isRTL: lang === "fa" }),
    [lang, setLang, t],
  );

  return <I18nContext.Provider value={value}>{children}</I18nContext.Provider>;
}

export function useI18n(): I18nValue {
  const ctx = useContext(I18nContext);
  if (!ctx) throw new Error("useI18n must be used inside I18nProvider");
  return ctx;
}
