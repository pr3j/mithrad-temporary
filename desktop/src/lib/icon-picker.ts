// src/lib/icon-picker.ts
// Lets the user pick a local image file and converts it to a base64 data-URI
// so it can be stored directly in the vault entry (no external dependency,
// no network request ever).
//
// Size limit: 128 KB for the RAW file (before base64 expansion ≈ 170 KB stored).
// We reject anything larger to keep vault file sizes sane. For reference, a
// 64×64 PNG favicon is typically 1-4 KB, a 256×256 is ~15 KB.
//
// Allowed MIME types: image/png, image/jpeg, image/gif, image/webp, image/svg+xml.
// SVG is accepted only because it's plain text and commonly used for logos, but
// note that SVG can contain script tags, we store it as-is and render it in an
// <img> element (not dangerouslySetInnerHTML), so scripts inside it are inert.

import { open } from "@tauri-apps/api/dialog";
import { readBinaryFile } from "@tauri-apps/api/fs";

const MAX_BYTES = 128 * 1024; // 128 KB raw
const ALLOWED_MIME = new Set([
  "image/png",
  "image/jpeg",
  "image/gif",
  "image/webp",
  "image/svg+xml",
]);

// Detect MIME type from the first few bytes (magic bytes), falling back to
// the file extension. We don't trust the OS-reported MIME type.
function detectMime(bytes: Uint8Array, path: string): string | null {
  if (bytes[0] === 0x89 && bytes[1] === 0x50) return "image/png";
  if (bytes[0] === 0xff && bytes[1] === 0xd8) return "image/jpeg";
  if (bytes[0] === 0x47 && bytes[1] === 0x49) return "image/gif";
  if (bytes[0] === 0x52 && bytes[1] === 0x49 && bytes[4] === 0x57)
    return "image/webp";

  const ext = path.split(".").pop()?.toLowerCase();
  if (ext === "svg") return "image/svg+xml";
  if (ext === "png") return "image/png";
  if (ext === "jpg" || ext === "jpeg") return "image/jpeg";
  if (ext === "gif") return "image/gif";
  if (ext === "webp") return "image/webp";

  return null;
}

function uint8ToBase64(bytes: Uint8Array): string {
  let binary = "";
  const chunk = 8192;
  for (let i = 0; i < bytes.length; i += chunk) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunk));
  }
  return btoa(binary);
}

export interface IconPickResult {
  dataUri: string; // ready to store in entry.icon_url
  mime: string;
  bytes: number;
}

export async function pickIconFromDisk(): Promise<IconPickResult | null> {
  const selected = await open({
    title: "Choose entry icon",
    filters: [
      {
        name: "Images",
        extensions: ["png", "jpg", "jpeg", "gif", "webp", "svg"],
      },
    ],
    multiple: false,
    directory: false,
  });

  if (!selected || typeof selected !== "string") return null;

  const raw = await readBinaryFile(selected);
  const bytes = new Uint8Array(raw);

  if (bytes.length > MAX_BYTES) {
    throw new Error(
      `Image too large (${Math.round(bytes.length / 1024)} KB). ` +
        `Please choose an image under 128 KB, a favicon or small logo works best.`,
    );
  }

  const mime = detectMime(bytes, selected);
  if (!mime || !ALLOWED_MIME.has(mime)) {
    throw new Error(
      "Unsupported image type. Please choose a PNG, JPEG, GIF, WebP, or SVG file.",
    );
  }

  const b64 = uint8ToBase64(bytes);
  const dataUri = `data:${mime};base64,${b64}`;

  return { dataUri, mime, bytes: bytes.length };
}
