// src/components/NewEntryTypePicker.tsx
// A bottom-sheet style modal shown when the user clicks the "+" button in
// VaultView. They pick the entry kind here; the main EntryForm then renders
// the appropriate fields for that kind.

import {
  IconCreditCard,
  IconFileText,
  IconFolder,
  IconKeyRound,
  IconTerminal,
  IconX,
} from "../lib/icons";
import { IconBadgeCheck } from "../lib/icons";
import type { EntryKind } from "../lib/tauri-bridge";
import { ALL_KINDS } from "../lib/entry-kinds";
import { useI18n } from "../lib/i18n";

interface Props {
  onSelect: (kind: EntryKind) => void;
  onCancel: () => void;
}

const ICON_MAP: Record<string, React.ComponentType<{ className?: string }>> = {
  IconKeyRound,
  IconCreditCard,
  IconTerminal,
  IconFileText,
  IconFolder,
  IconIdCard: IconBadgeCheck,
};

export default function NewEntryTypePicker({ onSelect, onCancel }: Props) {
  const { t } = useI18n();
  return (
    <div className="fixed inset-0 bg-black/60 backdrop-blur-sm flex items-end justify-center z-50 fade-in">
      <div
        className="bg-vault-surface border border-vault-border rounded-t-3xl w-full max-w-lg
 p-6 pb-8 shadow-2xl"
      >
        {/* Header */}
        <div className="flex items-center justify-between mb-5">
          <h2 className="text-sm font-semibold text-vault-text">
            {t("New Entry")}
          </h2>
          <button
            onClick={onCancel}
            className="text-vault-muted hover:text-vault-text transition-colors"
          >
            <IconX className="w-5 h-5" />
          </button>
        </div>

        {/* Kind grid */}
        <div className="grid grid-cols-2 gap-2">
          {ALL_KINDS.map((meta) => {
            const Icon = ICON_MAP[meta.iconName] ?? IconKeyRound;
            return (
              <button
                key={meta.kind}
                onClick={() => onSelect(meta.kind)}
                className="flex items-center gap-3 bg-vault-card border border-vault-border
 hover:border-vault-accent/40 hover:bg-vault-card/80
 rounded-2xl px-4 py-3.5 text-start transition-all group"
              >
                <div
                  className="w-9 h-9 rounded-xl bg-vault-surface border border-vault-border
 flex items-center justify-center shrink-0
 group-hover:border-vault-accent/30 transition-colors"
                >
                  <Icon className={`w-4 h-4 ${meta.color}`} />
                </div>
                <div className="min-w-0">
                  <p className="text-sm font-medium text-vault-text truncate">
                    {t(meta.label)}
                  </p>
                  <p className="text-xs text-vault-muted truncate">
                    {t(meta.description)}
                  </p>
                </div>
              </button>
            );
          })}
        </div>

        <p className="text-xs text-vault-muted text-center mt-4">
          {t("All types are encrypted with the same AES-256-GCM strength.")}
        </p>
      </div>
    </div>
  );
}
