// Release metadata injected by Vite at build time. These values come from
// package.json and the real build clock, so the About screen never shows a
// hand-edited date.

declare const __APP_VERSION__: string;
declare const __FIRST_PUBLISHED__: string;
declare const __BUILD_DATE__: string;

export const APP_VERSION =
  typeof __APP_VERSION__ !== "undefined" ? __APP_VERSION__ : "1.0.0";

export const FIRST_PUBLISHED =
  typeof __FIRST_PUBLISHED__ !== "undefined" ? __FIRST_PUBLISHED__ : "";

export const BUILD_DATE =
  typeof __BUILD_DATE__ !== "undefined" ? __BUILD_DATE__ : "";

export function formatReleaseDate(iso: string, lang: string): string {
  if (!iso) return "";
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) return iso;
  const locale = lang === "fa" ? "fa-IR" : lang === "de" ? "de-DE" : "en-US";
  return new Intl.DateTimeFormat(locale, {
    year: "numeric",
    month: "long",
    day: "numeric",
  }).format(date);
}
