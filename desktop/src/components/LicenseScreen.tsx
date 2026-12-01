// src/components/LicenseScreen.tsx
//
// Shown before the vault is available. Text comes from a local dictionary so
// the language switch works even before any vault settings exist.

import { useState } from "react";
import { open } from "@tauri-apps/api/dialog";
import {
  IconAlertCircle,
  IconCheckCircle,
  IconGlobe,
  IconLock,
  IconUpload,
} from "../lib/icons";
import { LANGUAGES, useI18n, type Lang } from "../lib/i18n";
import { LogoIcon } from "./LogoIcon";
import * as api from "../lib/tauri-bridge";

interface Props {
  initial: api.LicenseStatus | null;
  onActivated: (status: api.LicenseStatus) => void;
}

type Copy = {
  title: string;
  body: string;
  choose: string;
  checking: string;
  accepted: string;
  getLicense: string;
  offline: string;
  firstRun: string;
  language: string;
  missing: string;
  unreadable: string;
  invalid: string;
  signature: string;
  expired: string;
  product: string;
  write: string;
  generic: string;
};

const COPY: Record<Lang, Copy> = {
  en: {
    title: "Activate Mithrad",
    body: "Mithrad is licensed per copy. Choose the license file you received from Dahgan to unlock the app. The file is checked offline and stays on this device.",
    choose: "Choose license file",
    checking: "Checking license...",
    accepted: "License accepted",
    getLicense: "Get a license from Dahgan",
    offline: "The check runs offline and needs no internet.",
    firstRun: "This check happens only at the first start.",
    language: "Language",
    missing: "No license file was found on this device.",
    unreadable: "That file could not be read.",
    invalid: "That file is not a valid license.",
    signature: "The license signature is invalid or the file was modified.",
    expired: "This license has expired.",
    product: "This license belongs to another product.",
    write: "The license could not be saved. Check folder permissions and try again.",
    generic: "The license check failed. Choose a valid license file.",
  },
  fa: {
    title: "فعال‌سازی میثراد",
    body: "میثراد برای هر نسخه مجوز جداگانه دارد. فایل مجوزی که از داهگان دریافت کرده‌اید انتخاب کنید تا برنامه باز شود. فایل به صورت آفلاین بررسی می‌شود و روی همین دستگاه می‌ماند.",
    choose: "انتخاب فایل مجوز",
    checking: "در حال بررسی مجوز...",
    accepted: "مجوز تایید شد",
    getLicense: "دریافت مجوز از داهگان",
    offline: "بررسی مجوز آفلاین است و به اینترنت نیاز ندارد.",
    firstRun: "این بررسی فقط در شروع اول انجام می‌شود.",
    language: "زبان",
    missing: "فایل مجوزی روی این دستگاه پیدا نشد.",
    unreadable: "این فایل خوانده نشد.",
    invalid: "این فایل مجوز معتبر نیست.",
    signature: "امضای مجوز معتبر نیست یا فایل تغییر کرده است.",
    expired: "این مجوز منقضی شده است.",
    product: "این مجوز متعلق به محصول دیگری است.",
    write: "مجوز ذخیره نشد. دسترسی پوشه را بررسی کنید و دوباره تلاش کنید.",
    generic: "بررسی مجوز انجام نشد. یک فایل مجوز معتبر انتخاب کنید.",
  },
  de: {
    title: "Mithrad aktivieren",
    body: "Mithrad wird pro Kopie lizenziert. Wähle die Lizenzdatei, die du von Dahgan erhalten hast, um die App freizuschalten. Die Datei wird offline geprüft und bleibt auf diesem Gerät.",
    choose: "Lizenzdatei wählen",
    checking: "Lizenz wird geprüft...",
    accepted: "Lizenz akzeptiert",
    getLicense: "Lizenz bei Dahgan erhalten",
    offline: "Die Prüfung läuft offline und braucht kein Internet.",
    firstRun: "Diese Prüfung erfolgt nur beim ersten Start.",
    language: "Sprache",
    missing: "Auf diesem Gerät wurde keine Lizenzdatei gefunden.",
    unreadable: "Diese Datei konnte nicht gelesen werden.",
    invalid: "Diese Datei ist keine gültige Lizenz.",
    signature: "Die Lizenzsignatur ist ungültig oder die Datei wurde verändert.",
    expired: "Diese Lizenz ist abgelaufen.",
    product: "Diese Lizenz gehört zu einem anderen Produkt.",
    write: "Die Lizenz konnte nicht gespeichert werden. Prüfe die Ordnerrechte und versuche es erneut.",
    generic: "Die Lizenzprüfung ist fehlgeschlagen. Wähle eine gültige Lizenzdatei.",
  },
};

function reasonText(copy: Copy, reason: string | null | undefined): string {
  switch (reason) {
    case "missing_license_file":
      return copy.missing;
    case "unreadable_license_file":
      return copy.unreadable;
    case "invalid_license_file":
      return copy.invalid;
    case "invalid_signature":
      return copy.signature;
    case "expired":
      return copy.expired;
    case "wrong_product":
      return copy.product;
    case "license_write_failed":
      return copy.write;
    default:
      return copy.generic;
  }
}

export default function LicenseScreen({ initial, onActivated }: Props) {
  const { lang, setLang } = useI18n();
  const copy = COPY[lang];
  const [busy, setBusy] = useState(false);
  const [reason, setReason] = useState<string | null>(initial?.reason ?? null);
  const [accepted, setAccepted] = useState(false);

  const chooseFile = async () => {
    setReason(null);
    try {
      const selected = await open({
        multiple: false,
        directory: false,
        filters: [{ name: "Mithrad license", extensions: ["json", "lic"] }],
      });
      if (!selected || Array.isArray(selected)) return;

      setBusy(true);
      const status = await api.activateLicense(selected);
      if (status.licensed) {
        setAccepted(true);
        setTimeout(() => onActivated(status), 700);
      } else {
        setReason(status.reason ?? "invalid_license_file");
        setBusy(false);
      }
    } catch (error) {
      const code = String(error);
      const known = [
        "missing_license_file",
        "unreadable_license_file",
        "invalid_license_file",
        "invalid_signature",
        "expired",
        "wrong_product",
        "license_write_failed",
      ].find((value) => code.includes(value));
      setReason(known ?? "invalid_license_file");
      setBusy(false);
    }
  };

  return (
    <div className="min-h-screen bg-vault-bg flex flex-col">
      <header className="h-14 shrink-0 border-b border-vault-border bg-vault-surface flex items-center justify-between px-5">
        <div className="flex items-center gap-2">
          <LogoIcon className="w-6 h-6 object-contain" />
          <span className="text-sm font-semibold text-vault-text">Mithrad</span>
        </div>
        <div
          className="flex items-center gap-1"
          aria-label={copy.language}
          title={copy.language}
        >
          <IconGlobe className="w-4 h-4 text-vault-muted me-1" />
          {LANGUAGES.map((language) => (
            <button
              key={language.id}
              onClick={() => setLang(language.id)}
              className={`px-2.5 py-1 rounded-lg text-xs transition-colors ${
                lang === language.id
                  ? "bg-vault-accent/15 text-vault-accent"
                  : "text-vault-muted hover:text-vault-text"
              }`}
            >
              {language.native}
            </button>
          ))}
        </div>
      </header>

      <main className="flex-1 flex items-center justify-center px-6 py-10">
        <div className="w-full max-w-md fade-in">
          <div className="mb-6 flex flex-col items-center text-center gap-3">
            <div className="w-14 h-14 rounded-2xl bg-vault-accent/10 border border-vault-accent/30 flex items-center justify-center overflow-hidden">
              <LogoIcon className="w-8 h-8 object-contain" />
            </div>
            <div>
              <h1 className="text-xl font-semibold text-vault-text tracking-tight">
                {copy.title}
              </h1>
              <p className="text-xs text-vault-muted mt-2 leading-relaxed max-w-sm mx-auto">
                {copy.body}
              </p>
            </div>
          </div>

          <div className="bg-vault-surface border border-vault-border rounded-2xl p-6 space-y-4">
            {reason && !accepted && (
              <div className="flex items-start gap-2 rounded-xl border border-vault-danger/30 bg-vault-danger/10 px-3 py-2.5">
                <IconAlertCircle className="w-4 h-4 text-vault-danger shrink-0 mt-0.5" />
                <p className="text-xs text-vault-danger leading-relaxed">
                  {reasonText(copy, reason)}
                </p>
              </div>
            )}

            {accepted ? (
              <div className="flex flex-col items-center gap-2 py-3 text-vault-accent">
                <IconCheckCircle className="w-8 h-8" />
                <p className="text-sm font-medium">{copy.accepted}</p>
              </div>
            ) : (
              <button
                onClick={chooseFile}
                disabled={busy}
                className="w-full bg-vault-accent hover:bg-vault-accent/90 disabled:opacity-50
 text-on-accent rounded-xl py-3 text-sm font-medium transition-all
 flex items-center justify-center gap-2"
              >
                {busy ? (
                  <span className="w-4 h-4 border-2 border-white/30 border-t-white rounded-full animate-spin" />
                ) : (
                  <IconUpload className="w-4 h-4" />
                )}
                {busy ? copy.checking : copy.choose}
              </button>
            )}

            <div className="flex items-center gap-2 text-vault-muted">
              <span className="h-px flex-1 bg-vault-border" />
              <IconLock className="w-3.5 h-3.5" />
              <span className="h-px flex-1 bg-vault-border" />
            </div>

            <p className="text-[11px] text-vault-muted text-center leading-relaxed">
              {copy.offline}
              <br />
              {copy.firstRun}
            </p>
          </div>

          <button
            onClick={() => api.openUrl("https://dahgan.com").catch(() => {})}
            className="w-full mt-4 text-xs text-vault-muted hover:text-vault-accent transition-colors"
          >
            {copy.getLicense}
          </button>
        </div>
      </main>
    </div>
  );
}
