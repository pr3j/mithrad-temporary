// src/components/AttachmentsPanel.tsx
// Lazy-loaded per-entry attachment manager.
//
// DESIGN:
// Only metadata (filename, size, MIME type) is fetched on open.
// Actual file bytes are decrypted only when the user clicks "Download"
// (get_attachment_data IPC -> base64 string -> Blob -> <a> download trigger).
// Attachments are stored encrypted with the entry's tier key at rest.
// Max 25 MB per attachment (enforced Rust-side); no limit on count.

import { useState, useEffect, useRef } from "react";
import {
  IconAlertTriangle,
  IconDownload,
  IconFile,
  IconFileText,
  IconImage,
  IconPaperclip,
  IconTrash2,
  IconUpload,
} from "../lib/icons";
import type { AttachmentMeta } from "../lib/tauri-bridge";
import * as api from "../lib/tauri-bridge";
import { open } from "@tauri-apps/api/dialog";
import { readBinaryFile } from "@tauri-apps/api/fs";
import { useI18n } from "../lib/i18n";

interface Props {
  entryId: string;
}

function fileIcon(mime: string) {
  if (mime.startsWith("image/"))
    return <IconImage className="w-4 h-4 text-vault-accent" />;
  if (mime.startsWith("text/"))
    return <IconFileText className="w-4 h-4 text-vault-muted" />;
  return <IconFile className="w-4 h-4 text-vault-muted" />;
}

function fmtSize(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
}

function uint8ToBase64(bytes: Uint8Array): string {
  const chunk = 8192;
  let binary = "";
  for (let i = 0; i < bytes.length; i += chunk) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunk));
  }
  return btoa(binary);
}

function base64ToBlob(b64: string, mime: string): Blob {
  const binary = atob(b64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return new Blob([bytes], { type: mime });
}

export default function AttachmentsPanel({ entryId }: Props) {
  const { t } = useI18n();
  const [metas, setMetas] = useState<AttachmentMeta[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [uploading, setUploading] = useState(false);
  const [downloading, setDownloading] = useState<string | null>(null);
  const [deleting, setDeleting] = useState<string | null>(null);
  const [confirmDel, setConfirmDel] = useState<string | null>(null);

  const load = () => {
    setLoading(true);
    api
      .listAttachments(entryId)
      .then(setMetas)
      .catch((e) => setError(String(e)))
      .finally(() => setLoading(false));
  };

  useEffect(load, [entryId]);

  const upload = async () => {
    setError(null);
    try {
      const selected = await open({
        title: t("Choose file to attach"),
        multiple: false,
        directory: false,
      });
      if (!selected || typeof selected !== "string") return;
      setUploading(true);
      const raw = await readBinaryFile(selected);
      const bytes = new Uint8Array(raw);
      if (bytes.length > 25 * 1024 * 1024) {
        setError(t("File is too large. Maximum 25 MB per attachment."));
        setUploading(false);
        return;
      }
      const b64 = uint8ToBase64(bytes);
      const filename = selected.split(/[/\\]/).pop() ?? "file";
      const mime = guessMime(filename);
      await api.addAttachment(entryId, filename, mime, b64);
      load();
    } catch (e: any) {
      setError(String(e));
    } finally {
      setUploading(false);
    }
  };

  const download = async (meta: AttachmentMeta) => {
    setDownloading(meta.id);
    setError(null);
    try {
      const b64 = await api.getAttachmentData(entryId, meta.id);
      const blob = base64ToBlob(b64, meta.mime_type);
      const url = URL.createObjectURL(blob);
      const a = document.createElement("a");
      a.href = url;
      a.download = meta.filename;
      document.body.appendChild(a);
      a.click();
      document.body.removeChild(a);
      setTimeout(() => URL.revokeObjectURL(url), 1000);
    } catch (e: any) {
      setError(String(e));
    } finally {
      setDownloading(null);
    }
  };

  const doDelete = async (id: string) => {
    setDeleting(id);
    setConfirmDel(null);
    try {
      await api.deleteAttachment(entryId, id);
      setMetas((prev) => prev.filter((m) => m.id !== id));
    } catch (e: any) {
      setError(String(e));
    } finally {
      setDeleting(null);
    }
  };

  return (
    <div className="space-y-3">
      <div className="flex items-center justify-between">
        <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest flex items-center gap-2">
          <IconPaperclip className="w-3.5 h-3.5" />
          {t("Attachments")} {metas.length > 0 && <span>({metas.length})</span>}
        </p>
        <button
          onClick={upload}
          disabled={uploading}
          className="flex items-center gap-1.5 text-xs text-vault-accent border border-vault-accent/30
 hover:bg-vault-accent/5 rounded-lg px-2.5 py-1.5 transition-colors disabled:opacity-40"
        >
          <IconUpload className="w-3 h-3" />
          {uploading ? t("Encrypting...") : t("Attach file")}
        </button>
      </div>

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

      {loading && (
        <div className="flex justify-center py-4">
          <span className="w-4 h-4 border-2 border-vault-muted border-t-vault-accent rounded-full animate-spin" />
        </div>
      )}

      {!loading && metas.length === 0 && (
        <p className="text-xs text-vault-muted text-center py-4">
          {t(
            "No attachments yet. Files are encrypted with this entry's tier key.",
          )}
        </p>
      )}

      {!loading && metas.length > 0 && (
        <div className="space-y-1.5">
          {metas.map((meta) => (
            <div
              key={meta.id}
              className="flex items-center gap-3 bg-vault-card border border-vault-border
 rounded-xl px-3 py-2.5"
            >
              <div className="shrink-0">{fileIcon(meta.mime_type)}</div>
              <div className="flex-1 min-w-0">
                <p className="text-xs text-vault-text truncate font-medium">
                  {meta.filename}
                </p>
                <p className="text-xs text-vault-muted">
                  {fmtSize(meta.size)} · {meta.mime_type}
                </p>
              </div>
              <div className="flex items-center gap-1.5 shrink-0">
                <button
                  onClick={() => download(meta)}
                  disabled={downloading === meta.id}
                  title={t("Download (decrypts locally)")}
                  className="text-vault-muted hover:text-vault-accent transition-colors
 border border-vault-border hover:border-vault-accent/30
 rounded-lg p-1.5 disabled:opacity-40"
                >
                  <IconDownload className="w-3.5 h-3.5" />
                </button>
                {confirmDel === meta.id ? (
                  <div className="flex items-center gap-1">
                    <button
                      onClick={() => doDelete(meta.id)}
                      disabled={!!deleting}
                      className="text-xs text-vault-danger underline"
                    >
                      {t("Delete")}
                    </button>
                    <button
                      onClick={() => setConfirmDel(null)}
                      className="text-xs text-vault-muted underline"
                    >
                      {t("Cancel")}
                    </button>
                  </div>
                ) : (
                  <button
                    onClick={() => setConfirmDel(meta.id)}
                    disabled={!!deleting}
                    title={t("Remove attachment")}
                    className="text-vault-muted hover:text-vault-danger transition-colors
 border border-vault-border hover:border-vault-danger/30
 rounded-lg p-1.5 disabled:opacity-40"
                  >
                    <IconTrash2 className="w-3.5 h-3.5" />
                  </button>
                )}
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  );
}

function guessMime(filename: string): string {
  const ext = filename.split(".").pop()?.toLowerCase() ?? "";
  const map: Record<string, string> = {
    png: "image/png",
    jpg: "image/jpeg",
    jpeg: "image/jpeg",
    gif: "image/gif",
    webp: "image/webp",
    svg: "image/svg+xml",
    pdf: "application/pdf",
    txt: "text/plain",
    md: "text/markdown",
    csv: "text/csv",
    json: "application/json",
    zip: "application/zip",
    gz: "application/gzip",
    doc: "application/msword",
    docx: "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    mp4: "video/mp4",
    mp3: "audio/mpeg",
  };
  return map[ext] ?? "application/octet-stream";
}
