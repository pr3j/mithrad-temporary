// src/components/FolderGroup.tsx
// A collapsible folder group header + entry list in VaultView.
// Folders are just regular Entry objects with entry_kind="folder"; other
// entries reference them via folder_id. This component renders one group.

import { useState } from "react";
import {
  IconFolder,
  IconFolderOpen,
  IconChevronRight,
  IconChevronDown,
} from "../lib/icons";
import type { EntrySummary } from "../lib/tauri-bridge";
import EntryCard from "./EntryCard";
import { useI18n } from "../lib/i18n";

interface Props {
  folder: EntrySummary; // the folder entry itself
  entries: EntrySummary[]; // entries that belong to this folder
  onSelect: (e: EntrySummary) => void;
  onTogglePin?: (id: string) => void;
  defaultOpen: boolean;
}

export default function FolderGroup({
  folder,
  entries,
  onSelect,
  onTogglePin,
  defaultOpen,
}: Props) {
  const [open, setOpen] = useState(defaultOpen);
  const { t } = useI18n();

  return (
    <div className="space-y-1">
      {/* Folder header */}
      <button
        onClick={() => setOpen((v) => !v)}
        className="w-full flex items-center gap-2 px-2 py-2 rounded-xl
 hover:bg-vault-card/60 transition-colors group text-start"
      >
        <span className="text-yellow-400">
          {open ? (
            <IconFolderOpen className="w-4 h-4" />
          ) : (
            <IconFolder className="w-4 h-4" />
          )}
        </span>
        <span className="flex-1 text-sm font-semibold text-vault-text truncate">
          {folder.title}
        </span>
        <span className="text-xs text-vault-muted tabular-nums">
          {entries.length}
        </span>
        <span className="text-vault-muted">
          {open ? (
            <IconChevronDown className="w-3.5 h-3.5" />
          ) : (
            <IconChevronRight className="w-3.5 h-3.5 rtl:rotate-180" />
          )}
        </span>
      </button>

      {/* Entries inside folder */}
      {open && entries.length > 0 && (
        <div className="ms-4 ps-3 border-s border-vault-border space-y-1.5">
          {entries.map((e) => (
            <EntryCard
              key={e.id}
              entry={e}
              onClick={() => onSelect(e)}
              onTogglePin={onTogglePin}
            />
          ))}
        </div>
      )}

      {open && entries.length === 0 && (
        <p className="ms-7 text-xs text-vault-muted py-2">{t("Empty folder")}</p>
      )}
    </div>
  );
}
