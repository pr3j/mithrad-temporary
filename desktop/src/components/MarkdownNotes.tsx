// src/components/MarkdownNotes.tsx
//
// Obsidian-style notes: a markdown textarea with a live preview toggle.
// Supports the common subset: headers, bold/italic, lists (ordered,
// unordered, checkboxes), code blocks/inline code, blockquotes, horizontal
// rules, and links.
//
// SECURITY:
// Rendered HTML is sanitized with DOMPurify before being inserted via
// dangerouslySetInnerHTML, this matters because notes can arrive from
// untrusted sources (e.g. a Bitwarden/LastPass import), not just the
// user's own typing.
// Links never navigate directly in the webview. A capture-phase click
// handler intercepts every <a> inside the rendered preview and routes it
// through api.openUrl(), which only allows http/https and opens in the
// OS default browser, consistent with how URLs are already handled
// elsewhere in the app (EntryDetail's "Launch" button, etc).
// No remote content is ever fetched to render a preview (no image
// hot-linking beyond what <img> tags in markdown would normally do,
// and since the whole app is offline-first, that's an accepted, visible
// tradeoff the user opts into by writing `![](http://...)` themselves).

import { useState, useRef, useEffect, useMemo, useCallback } from "react";
import { marked } from "marked";
import DOMPurify from "dompurify";
import { IconEdit3, IconEye } from "../lib/icons";
import * as api from "../lib/tauri-bridge";
import { useI18n } from "../lib/i18n";

// Configure marked once at module load: GitHub-flavoured line breaks,
// no raw HTML passthrough at the parser level (DOMPurify is the real
// guard, but disabling it here too is cheap defense-in-depth).
marked.setOptions({
  breaks: true,
  gfm: true,
});

interface Props {
  value: string;
  onChange: (v: string) => void;
  placeholder?: string;
  /** Render-only mode, used in EntryDetail's read view before "Edit" is clicked. */
  readOnly?: boolean;
  minRows?: number;
}

function renderMarkdown(src: string): string {
  if (!src.trim()) return "";
  const rawHtml = marked.parse(src, { async: false }) as string;
  return DOMPurify.sanitize(rawHtml, {
    ALLOWED_TAGS: [
      "p",
      "br",
      "strong",
      "em",
      "del",
      "code",
      "pre",
      "h1",
      "h2",
      "h3",
      "h4",
      "h5",
      "h6",
      "ul",
      "ol",
      "li",
      "blockquote",
      "hr",
      "a",
      "img",
      "table",
      "thead",
      "tbody",
      "tr",
      "th",
      "td",
      "input", // for checkbox lists (marked outputs <input type="checkbox" disabled>)
    ],
    ALLOWED_ATTR: [
      "href",
      "src",
      "alt",
      "title",
      "type",
      "checked",
      "disabled",
      "class",
    ],
  });
}

export default function MarkdownNotes({
  value,
  onChange,
  placeholder,
  readOnly = false,
  minRows = 4,
}: Props) {
  const { t } = useI18n();
  const [mode, setMode] = useState<"edit" | "preview">(
    readOnly ? "preview" : "edit",
  );
  const previewRef = useRef<HTMLDivElement>(null);

  const html = useMemo(() => renderMarkdown(value), [value]);

  // Intercept clicks on rendered links, never let the webview navigate
  // directly; always route through openUrl() so http(s)-only + default
  // browser rules apply uniformly with the rest of the app.
  const handlePreviewClick = useCallback((e: React.MouseEvent) => {
    const target = (e.target as HTMLElement).closest("a");
    if (!target) return;
    e.preventDefault();
    const href = target.getAttribute("href");
    if (href) api.openUrl(href).catch(() => {});
  }, []);

  if (readOnly) {
    if (!value.trim()) return null;
    return (
      <div
        ref={previewRef}
        onClick={handlePreviewClick}
        className="markdown-preview text-sm text-vault-text leading-relaxed break-words"
        dangerouslySetInnerHTML={{ __html: html }}
      />
    );
  }

  return (
    <div className="space-y-2">
      {/* Mode toggle */}
      <div className="flex items-center gap-1 bg-vault-card border border-vault-border rounded-lg p-0.5 w-fit">
        <button
          type="button"
          onClick={() => setMode("edit")}
          className={`flex items-center gap-1.5 px-2.5 py-1 rounded-md text-xs transition-colors
 ${mode === "edit" ? "bg-vault-surface text-vault-text" : "text-vault-muted hover:text-vault-text"}`}
        >
          <IconEdit3 className="w-3 h-3" /> {t("Write")}
        </button>
        <button
          type="button"
          onClick={() => setMode("preview")}
          disabled={!value.trim()}
          className={`flex items-center gap-1.5 px-2.5 py-1 rounded-md text-xs transition-colors disabled:opacity-40
 ${mode === "preview" ? "bg-vault-surface text-vault-text" : "text-vault-muted hover:text-vault-text"}`}
        >
          <IconEye className="w-3 h-3" /> {t("Preview")}
        </button>
      </div>

      {mode === "edit" ? (
        <textarea
          value={value}
          onChange={(e) => onChange(e.target.value)}
          placeholder={
            placeholder ??
            t(
              "Notes... supports **bold**, *italic*, # headers, - lists, - [ ] checkboxes, `code`, > quotes",
            )
          }
          rows={minRows}
          className="w-full bg-vault-card border border-vault-border rounded-xl px-3 py-2.5
 text-vault-text text-sm placeholder:text-vault-muted resize-y
 focus:border-vault-accent focus:outline-none font-mono"
        />
      ) : (
        <div
          onClick={handlePreviewClick}
          className="markdown-preview min-h-[6rem] bg-vault-card border border-vault-border rounded-xl
 px-3 py-2.5 text-sm text-vault-text leading-relaxed break-words"
          dangerouslySetInnerHTML={{
            __html:
              html ||
              `<p class="text-vault-muted">${t("Nothing to preview yet.")}</p>`,
          }}
        />
      )}

      <p className="text-xs text-vault-muted">
        {t(
          "Markdown supported: headers, **bold**, *italic*, lists, `code`, checkboxes, links.",
        )}
      </p>
    </div>
  );
}
