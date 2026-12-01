// src/components/EntryCard.tsx
import { formatDistanceToNow } from "date-fns";
import { faIR as faLocale, de as deLocale } from "date-fns/locale";
import {
  IconStar,
  IconKey,
  IconGlobe,
  IconChevronRight,
  IconClock,
  IconTag,
  IconPin,
} from "../lib/icons";
import type { EntrySummary } from "../lib/tauri-bridge";
import { EntryIcon } from "./EntryIcon";
import EntryKindIcon from "./EntryKindIcon";
import { useI18n } from "../lib/i18n";

interface Props {
  entry: EntrySummary;
  onClick: () => void;
  onTogglePin?: (id: string) => void;
}

export default function EntryCard({ entry, onClick, onTogglePin }: Props) {
  const { lang, t } = useI18n();
  const updated = formatDistanceToNow(new Date(entry.updated_at * 1000), {
    addSuffix: true,
    locale: lang === "fa" ? faLocale : lang === "de" ? deLocale : undefined,
  });
  const isExpired =
    entry.days_until_expiry !== null && entry.days_until_expiry < 0;
  const isExpiringSoon =
    entry.days_until_expiry !== null &&
    entry.days_until_expiry >= 0 &&
    entry.days_until_expiry <= 7;
  return (
    <div
      role="button"
      tabIndex={0}
      onClick={onClick}
      onKeyDown={(e) => {
        if (e.target !== e.currentTarget) return;
        if (e.key === "Enter" || e.key === " ") {
          e.preventDefault();
          onClick();
        }
      }}
      className={`w-full bg-vault-surface border hover:border-[#d4b26a]/30
 rounded-xl p-4 text-start transition-all hover:bg-vault-card group fade-in cursor-pointer
 ${isExpired ? "border-vault-warn/30" : "border-vault-border"}
 ${entry.pinned ? "ring-1 ring-vault-accent/25" : ""}`}
    >
      <div className="flex items-start justify-between gap-3">
        <div className="relative shrink-0 mt-0.5">
          <EntryIcon title={entry.title} iconUrl={entry.icon_url} size="sm" />
          {entry.entry_kind !== "login" && (
            <div
              className="absolute -bottom-1 -end-1 w-4 h-4 rounded-full bg-vault-bg border border-vault-border
 flex items-center justify-center"
            >
              <EntryKindIcon kind={entry.entry_kind} className="w-2.5 h-2.5" />
            </div>
          )}
        </div>
        <div className="flex-1 min-w-0">
          <div className="flex items-center gap-2 mb-1 flex-wrap">
            <p className="font-medium text-vault-text text-sm truncate">
              {entry.title}
            </p>
            {entry.favorite && (
              <IconStar className="w-3 h-3 text-vault-warn shrink-0" />
            )}
            {entry.has_totp && (
              <Badge
                label="2FA"
                color="text-vault-ok bg-vault-ok/10 border-vault-ok/20"
              />
            )}
            {isExpired && (
              <Badge
                label={t("Expired")}
                color="text-vault-warn bg-vault-warn/10 border-vault-warn/20"
              />
            )}
            {isExpiringSoon && !isExpired && (
              <Badge
                label={t("Expiring")}
                color="text-vault-warn bg-vault-warn/10 border-vault-warn/20"
              />
            )}
            {entry.custom_field_count > 0 && (
              <Badge
                label={`+${entry.custom_field_count}`}
                color="text-vault-muted bg-vault-card border-vault-border"
              />
            )}
          </div>
          <div className="flex items-center gap-3 text-xs text-vault-muted min-w-0">
            <span className="flex items-center gap-1 truncate min-w-0">
              <IconKey className="w-3 h-3 shrink-0" />
              <span className="truncate">
                {entry.username || t("No username")}
              </span>
            </span>
            {entry.url && (
              <span className="flex items-center gap-1 truncate min-w-0">
                <IconGlobe className="w-3 h-3 shrink-0" />
                <span className="truncate">
                  {entry.url.replace(/^https?:\/\//, "")}
                </span>
              </span>
            )}
          </div>
        </div>
        <div className="flex flex-col items-end gap-1 shrink-0">
          {onTogglePin && (
            <button
              type="button"
              onClick={(e) => {
                e.stopPropagation();
                onTogglePin(entry.id);
              }}
              title={entry.pinned ? t("Unpin") : t("Pin to top")}
              aria-label={entry.pinned ? t("Unpin") : t("Pin to top")}
              aria-pressed={entry.pinned}
              className={`p-1 rounded-md transition-colors ${
                entry.pinned
                  ? "text-vault-accent bg-vault-accent/10"
                  : "text-vault-muted hover:text-vault-text hover:bg-vault-card"
              }`}
            >
              <IconPin className="w-3.5 h-3.5" />
            </button>
          )}
          <IconChevronRight className="w-4 h-4 text-vault-muted group-hover:text-vault-accent transition-colors rtl:rotate-180" />
          <span className="text-xs text-vault-muted flex items-center gap-1">
            <IconClock className="w-2.5 h-2.5" />
            {updated}
          </span>
          {entry.password_age_days > 0 && (
            <span
              className={`text-xs ${entry.password_age_days > 180 ? "text-vault-warn" : "text-vault-muted"}`}
            >
              {t("pw: {days}d", { days: entry.password_age_days })}
            </span>
          )}
        </div>
      </div>
      {entry.tags.length > 0 && (
        <div className="flex items-center gap-1.5 mt-2 flex-wrap">
          {entry.tags.map((tag) => (
            <span
              key={tag}
              className="text-xs bg-vault-card border border-vault-border text-vault-muted
 rounded-md px-2 py-0.5 flex items-center gap-1 break-all max-w-full"
            >
              <IconTag className="w-2.5 h-2.5" />
              {tag}
            </span>
          ))}
        </div>
      )}
    </div>
  );
}

function Badge({ label, color }: { label: string; color: string }) {
  return (
    <span
      className={`text-xs border rounded-md px-1.5 py-0.5 font-mono shrink-0 ${color}`}
    >
      {label}
    </span>
  );
}
