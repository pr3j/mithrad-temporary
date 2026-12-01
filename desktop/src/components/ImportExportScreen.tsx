// src/components/ImportExportScreen.tsx
// Import from: Bitwarden JSON, LastPass CSV, Mithrad native JSON
// Export to: Mithrad JSON, CSV (with explicit plaintext warning)
//
// Nothing in this screen talks to the network. All parsing happens on the Rust
// side and passwords are encrypted before any vault write.

import { useState } from "react";
import {
  IconAlertTriangle,
  IconArrowLeft,
  IconCheck,
  IconChevronRight,
  IconDownload,
  IconShield,
  IconUpload,
} from "../lib/icons";
import type { Tier, ImportFormat, ExportFormat } from "../lib/tauri-bridge";
import * as api from "../lib/tauri-bridge";
import { useI18n } from "../lib/i18n";
import { open, save } from "@tauri-apps/api/dialog";
import { readTextFile, writeTextFile } from "@tauri-apps/api/fs";

interface Props {
  onBack: () => void;
}

type Panel = "menu" | "import" | "export";

export default function ImportExportScreen({ onBack }: Props) {
  const { t } = useI18n();
  const [panel, setPanel] = useState<Panel>("menu");

  return (
    <div className="h-screen bg-vault-bg flex flex-col">
      <header className="h-14 border-b border-vault-border flex items-center gap-3 px-5 bg-vault-surface shrink-0">
        <button
          onClick={panel === "menu" ? onBack : () => setPanel("menu")}
          aria-label={t("Back")}
          className="text-vault-muted hover:text-vault-text transition-colors"
        >
          <IconArrowLeft className="w-5 h-5 rtl:rotate-180" />
        </button>
        <h1 className="text-sm font-semibold text-vault-text">
          {panel === "menu"
            ? t("Import / Export")
            : panel === "import"
              ? t("Import")
              : t("Export")}
        </h1>
      </header>

      <div className="flex-1 overflow-y-auto p-5">
        <div className="max-w-lg mx-auto">
          {panel === "menu" && (
            <MenuPanel
              onImport={() => setPanel("import")}
              onExport={() => setPanel("export")}
            />
          )}
          {panel === "import" && <ImportPanel />}
          {panel === "export" && <ExportPanel />}
        </div>
      </div>
    </div>
  );
}

// Menu

function MenuPanel({
  onImport,
  onExport,
}: {
  onImport: () => void;
  onExport: () => void;
}) {
  const { t } = useI18n();
  return (
    <div className="space-y-3">
      <div className="bg-vault-surface border border-vault-border rounded-2xl overflow-hidden">
        <button
          onClick={onImport}
          className="w-full flex items-center gap-4 px-5 py-4 hover:bg-vault-card/50 transition-colors text-start border-b border-vault-border"
        >
          <div
            className="w-9 h-9 rounded-xl bg-vault-accent/10 border border-vault-accent/20
 flex items-center justify-center shrink-0"
          >
            <IconUpload className="w-4 h-4 text-vault-accent" />
          </div>
          <div className="flex-1">
            <p className="text-sm font-medium text-vault-text">{t("Import")}</p>
            <p className="text-xs text-vault-muted mt-0.5">
              {t("Bitwarden JSON, LastPass CSV, Mithrad JSON")}
            </p>
          </div>
          <IconChevronRight className="w-4 h-4 text-vault-muted rtl:rotate-180" />
        </button>
        <button
          onClick={onExport}
          className="w-full flex items-center gap-4 px-5 py-4 hover:bg-vault-card/50 transition-colors text-start"
        >
          <div
            className="w-9 h-9 rounded-xl bg-vault-warn/10 border border-vault-warn/20
 flex items-center justify-center shrink-0"
          >
            <IconDownload className="w-4 h-4 text-vault-warn" />
          </div>
          <div className="flex-1">
            <p className="text-sm font-medium text-vault-text">{t("Export")}</p>
            <p className="text-xs text-vault-muted mt-0.5">
              {t("Mithrad JSON, CSV (plaintext, handle with care)")}
            </p>
          </div>
          <IconChevronRight className="w-4 h-4 text-vault-muted rtl:rotate-180" />
        </button>
      </div>

      <div className="px-4 py-3 bg-vault-surface border border-vault-border rounded-xl">
        <p className="text-xs text-vault-muted leading-relaxed flex gap-2">
          <IconShield className="w-3.5 h-3.5 text-vault-ok shrink-0 mt-0.5" />
          {t("Imports are encrypted with the target tier key right away, passwords are never stored in plaintext. TOTP secrets are included where the export provides them.")}
        </p>
      </div>
    </div>
  );
}

// Import

const IMPORT_FORMATS: {
  id: ImportFormat;
  label: string;
  desc: string;
  hint: string;
}[] = [
  {
    id: "bitwarden_json",
    label: "Bitwarden JSON",
    desc: "Unencrypted JSON export from Bitwarden",
    hint: "In Bitwarden: Tools -> Export Vault -> Format: JSON (unencrypted)",
  },
  {
    id: "lastpass_csv",
    label: "LastPass CSV",
    desc: "CSV export from the LastPass vault",
    hint: "In LastPass: Account Options -> Advanced -> Export",
  },
  {
    id: "1password_csv",
    label: "1Password CSV",
    desc: "CSV export from 1Password 7/8 desktop app",
    hint: "In 1Password: select items -> right-click -> Export -> CSV",
  },
  {
    id: "1password_1pux",
    label: "1Password 1PUX",
    desc: "Paste the export.data JSON found inside the .1pux file",
    hint: "1PUX is a ZIP, rename it to .zip, extract it, and open export.data in a text editor. Paste its full contents here.",
  },
  {
    id: "mithrad_json",
    label: "Mithrad JSON",
    desc: "A plain JSON export from another Mithrad vault",
    hint: "Use File -> Export -> JSON from within Mithrad",
  },
];

function ImportPanel() {
  const { t } = useI18n();
  const [format, setFormat] = useState<ImportFormat>("bitwarden_json");
  const [tier, setTier] = useState<Tier>("mid");
  const [result, setResult] = useState<api.ImportResult | null>(null);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [filename, setFilename] = useState<string | null>(null);
  const [fileData, setFileData] = useState<string | null>(null);

  const pickFile = async () => {
    setError(null);
    setResult(null);
    const extMap: Record<string, string[]> = {
      bitwarden_json: ["json"],
      mithrad_json: ["json"],
      "1password_1pux": ["json", "txt", "data"],
      lastpass_csv: ["csv"],
      "1password_csv": ["csv"],
    };
    const ext = extMap[format] ?? ["json"];
    const selected = await open({
      title: t("Choose import file"),
      filters: [{ name: t("Data"), extensions: ext }],
      multiple: false,
      directory: false,
    });
    if (!selected || typeof selected !== "string") return;
    try {
      const data = await readTextFile(selected);
      setFileData(data);
      setFilename(selected.split(/[/\\]/).pop() ?? selected);
    } catch (e: any) {
      setError(String(e));
    }
  };

  const doImport = async () => {
    if (!fileData) return;
    setLoading(true);
    setError(null);
    try {
      const r = await api.importEntries(format, fileData, tier);
      setResult(r);
    } catch (e: any) {
      setError(String(e));
    }
    setLoading(false);
  };

  const chosen = IMPORT_FORMATS.find((f) => f.id === format)!;

  return (
    <div className="space-y-4">
      {/* Format picker */}
      <div className="bg-vault-surface border border-vault-border rounded-2xl overflow-hidden">
        {IMPORT_FORMATS.map((f, i) => (
          <button
            key={f.id}
            onClick={() => {
              setFormat(f.id);
              setFileData(null);
              setFilename(null);
              setResult(null);
            }}
            className={`w-full flex items-start gap-3 px-4 py-3 text-start transition-colors
 ${i > 0 ? "border-t border-vault-border" : ""}
 ${format === f.id ? "bg-vault-accent/5" : "hover:bg-vault-card/50"}`}
          >
            <div
              className={`w-4 h-4 rounded-full border-2 mt-0.5 shrink-0 flex items-center justify-center
 ${format === f.id ? "border-vault-accent bg-vault-accent" : "border-vault-muted"}`}
            >
              {format === f.id && (
                <span className="w-1.5 h-1.5 rounded-full bg-white" />
              )}
            </div>
            <div>
              <p
                className={`text-sm font-medium ${format === f.id ? "text-vault-accent" : "text-vault-text"}`}
              >
                {f.label}
              </p>
              <p className="text-xs text-vault-muted mt-0.5">{t(f.desc)}</p>
            </div>
          </button>
        ))}
      </div>

      {/* Hint */}
      <p className="text-xs text-vault-muted bg-vault-card border border-vault-border rounded-xl px-4 py-3">
        {t(chosen.hint)}
      </p>

      {/* Tier select */}
      <div className="space-y-1.5">
        <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest">
          {t("Import into tier")}
        </p>
        <div className="grid grid-cols-3 gap-2">
          {(["low", "mid", "high"] as Tier[]).map((tierId) => (
            <button
              key={tierId}
              onClick={() => setTier(tierId)}
              className={`rounded-xl border py-2 text-xs transition-all font-medium
 ${
   tier === tierId
     ? "border-vault-accent/60 bg-vault-accent/5 text-vault-accent"
     : "border-vault-border text-vault-muted hover:text-vault-text"
 }`}
            >
              {tierId === "low"
                ? t("Low (Decoy)")
                : tierId === "mid"
                  ? t("Mid (Daily)")
                  : t("High (Sensitive)")}
            </button>
          ))}
        </div>
      </div>

      {/* File pick */}
      <div className="space-y-2">
        <button
          onClick={pickFile}
          className="w-full flex items-center justify-center gap-2 py-3 border-2 border-dashed
 border-vault-border hover:border-vault-accent/40 rounded-xl text-sm text-vault-muted
 hover:text-vault-accent transition-colors"
        >
          <IconUpload className="w-4 h-4" />
          {filename ? filename : t("Choose file...")}
        </button>

        {fileData && (
          <button
            onClick={doImport}
            disabled={loading}
            className="w-full bg-vault-accent/10 border border-vault-accent/30 hover:bg-vault-accent/20
 text-vault-accent rounded-xl py-2.5 text-sm font-medium transition-colors disabled:opacity-50"
          >
            {loading
              ? t("Importing...")
              : t("Import into {tier} tier", {
                  tier:
                    tier === "low"
                      ? t("Low")
                      : tier === "mid"
                        ? t("Mid")
                        : t("High"),
                })}
          </button>
        )}
      </div>

      {/* Error */}
      {error && (
        <div
          className="flex items-center gap-2 text-xs text-vault-danger bg-vault-danger/5
 border border-vault-danger/20 rounded-xl px-3 py-2"
        >
          <IconAlertTriangle className="w-3.5 h-3.5 shrink-0" /> {error}
        </div>
      )}

      {/* Result */}
      {result && (
        <div className="bg-vault-ok/5 border border-vault-ok/20 rounded-xl px-4 py-3 space-y-2 fade-in">
          <p className="text-sm text-vault-ok flex items-center gap-2">
            <IconCheck className="w-4 h-4" />
            {t("Import complete")}
          </p>
          <div className="text-xs text-vault-muted space-y-1">
            <p>
              {t("{count} entries imported", { count: result.imported })}
            </p>
            {result.skipped > 0 && (
              <p>
                {t("{count} skipped (empty or invalid)", {
                  count: result.skipped,
                })}
              </p>
            )}
            {result.errors.length > 0 && (
              <div className="mt-2 space-y-1 text-vault-danger">
                {result.errors.map((e, i) => (
                  <p key={i} className="flex items-start gap-1.5">
                    <IconAlertTriangle className="w-3 h-3 shrink-0 mt-0.5" /> {e}
                  </p>
                ))}
              </div>
            )}
          </div>
        </div>
      )}
    </div>
  );
}

// Export

function ExportPanel() {
  const { t } = useI18n();
  const [tier, setTier] = useState<Tier>("mid");
  const [format, setFormat] = useState<ExportFormat>("json");
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [done, setDone] = useState(false);
  const [confirmed, setConfirmed] = useState(false);

  const doExport = async () => {
    setLoading(true);
    setError(null);
    setDone(false);
    try {
      const content = await api.exportEntries(tier, format);
      const ext = format === "json" ? "json" : "csv";
      const path = await save({
        title: t("Save Mithrad export"),
        filters: [
          { name: format === "json" ? "JSON" : "CSV", extensions: [ext] },
        ],
        defaultPath: `mithrad-export-${tier}.${ext}`,
      });
      if (!path) {
        setLoading(false);
        return;
      }
      await writeTextFile(path, content);
      setDone(true);
      setConfirmed(false);
    } catch (e: any) {
      setError(String(e));
    }
    setLoading(false);
  };

  return (
    <div className="space-y-4">
      {/* Plaintext warning */}
      <div className="flex items-start gap-3 bg-vault-danger/5 border border-vault-danger/30 rounded-xl px-4 py-3">
        <IconAlertTriangle className="w-4 h-4 text-vault-danger shrink-0 mt-0.5" />
        <p className="text-xs text-vault-danger leading-relaxed">
          <strong>{t("Exported files contain plaintext passwords.")}</strong>{" "}
          {t("Store or transfer them with extreme care. TOTP secrets are not included in exports.")}
        </p>
      </div>

      {/* Tier */}
      <div className="space-y-1.5">
        <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest">
          {t("Tier to export")}
        </p>
        <div className="grid grid-cols-3 gap-2">
          {(["low", "mid", "high"] as Tier[]).map((tierId) => (
            <button
              key={tierId}
              onClick={() => {
                setTier(tierId);
                setDone(false);
              }}
              className={`rounded-xl border py-2 text-xs transition-all font-medium
 ${
   tier === tierId
     ? "border-vault-accent/60 bg-vault-accent/5 text-vault-accent"
     : "border-vault-border text-vault-muted hover:text-vault-text"
 }`}
            >
              {tierId === "low"
                ? t("Low")
                : tierId === "mid"
                  ? t("Mid")
                  : t("High")}
            </button>
          ))}
        </div>
      </div>

      {/* Format */}
      <div className="space-y-1.5">
        <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest">
          {t("Format")}
        </p>
        <div className="grid grid-cols-2 gap-2">
          {(["json", "csv"] as ExportFormat[]).map((f) => (
            <button
              key={f}
              onClick={() => {
                setFormat(f);
                setDone(false);
              }}
              className={`rounded-xl border py-2 text-xs transition-all font-medium
 ${
   format === f
     ? "border-vault-accent/60 bg-vault-accent/5 text-vault-accent"
     : "border-vault-border text-vault-muted hover:text-vault-text"
 }`}
            >
              {f === "json" ? t("Mithrad JSON") : t("CSV (universal)")}
            </button>
          ))}
        </div>
      </div>

      {/* Confirmation checkbox */}
      <label className="flex items-start gap-2.5 cursor-pointer">
        <input
          type="checkbox"
          checked={confirmed}
          onChange={(e) => setConfirmed(e.target.checked)}
          className="mt-0.5 accent-vault-accent"
        />
        <span className="text-xs text-vault-muted leading-relaxed">
          {t("I understand this file will contain")}{" "}
          <strong className="text-vault-danger">
            {t("plaintext passwords")}
          </strong>{" "}
          {t("and I will keep it secure.")}
        </span>
      </label>

      <button
        onClick={doExport}
        disabled={!confirmed || loading}
        className="w-full flex items-center justify-center gap-2 bg-vault-warn/10 border border-vault-warn/30
 hover:bg-vault-warn/20 text-vault-warn rounded-xl py-2.5 text-sm font-medium
 transition-colors disabled:opacity-40"
      >
        <IconDownload className="w-4 h-4" />
        {loading
          ? t("Exporting...")
          : t("Export {tier} as {format}", {
              tier:
                tier === "low" ? t("Low") : tier === "mid" ? t("Mid") : t("High"),
              format: format.toUpperCase(),
            })}
      </button>

      {error && (
        <div
          className="flex items-center gap-2 text-xs text-vault-danger bg-vault-danger/5
 border border-vault-danger/20 rounded-xl px-3 py-2"
        >
          <IconAlertTriangle className="w-3.5 h-3.5 shrink-0" /> {error}
        </div>
      )}

      {done && (
        <div
          className="flex items-center gap-2 text-xs text-vault-ok bg-vault-ok/5
 border border-vault-ok/20 rounded-xl px-3 py-2 fade-in"
        >
          <IconCheck className="w-3.5 h-3.5" /> {t("File saved successfully.")}
        </div>
      )}
    </div>
  );
}
