// src/components/SecurityReportScreen.tsx
import { useState, useEffect } from "react";
import {
  IconArrowLeft,
  IconClock,
  IconRefreshCw,
  IconUsers,
} from "../lib/icons";
import { IconTrendingUp } from "../lib/icons";
import type { SecurityReport, Tier } from "../lib/tauri-bridge";
import * as api from "../lib/tauri-bridge";
import { useI18n } from "../lib/i18n";

interface Props {
  activeTier: Tier;
  onBack: () => void;
}

const TIER_LABELS: Record<Tier, string> = {
  low: "Low",
  mid: "Mid",
  high: "High",
};

export default function SecurityReportScreen({ activeTier, onBack }: Props) {
  const { t } = useI18n();
  const [tier, setTier] = useState<Tier>(activeTier);
  const [report, setReport] = useState<SecurityReport | null>(null);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const load = async (t: Tier) => {
    setLoading(true);
    setError(null);
    try {
      const r = await api.securityReport(t);
      setReport(r);
    } catch (e: any) {
      setError(e.toString());
    }
    setLoading(false);
  };

  useEffect(() => {
    load(tier);
  }, [tier]);

  const scoreColor = (s: number) =>
    s >= 80
      ? "#00c896"
      : s >= 60
        ? "#4ade80"
        : s >= 40
          ? "#facc15"
          : s >= 20
            ? "#ff8800"
            : "#ff4444";

  return (
    <div className="h-screen bg-vault-bg flex flex-col">
      <header className="h-14 border-b border-vault-border flex items-center gap-3 px-5 bg-vault-surface shrink-0">
        <button
          onClick={onBack}
          aria-label={t("Back")}
          className="text-vault-muted hover:text-vault-text"
        >
          <IconArrowLeft className="w-5 h-5 rtl:rotate-180" />
        </button>
        <h1 className="text-sm font-semibold text-vault-text">
          {t("Security Report")}
        </h1>

        {/* Tier selector */}
        <div className="ms-auto flex gap-1.5">
          {(["low", "mid", "high"] as Tier[]).map((tierId) => (
            <button
              key={tierId}
              onClick={() => setTier(tierId)}
              className={`px-3 py-1.5 rounded-xl border text-xs font-medium transition-all
 ${
   tier === tierId
     ? tierId === "low"
       ? "bg-vault-low/10 border-vault-low/40 text-vault-low"
       : tierId === "mid"
         ? "bg-vault-mid/10 border-vault-mid/40 text-vault-mid"
         : "bg-vault-high/10 border-vault-high/40 text-vault-high"
     : "bg-vault-surface border-vault-border text-vault-muted hover:text-vault-text"
 }`}
            >
              {t(TIER_LABELS[tierId])}
            </button>
          ))}
        </div>
      </header>

      <div className="flex-1 overflow-y-auto p-5">
        {loading && (
          <div className="flex items-center justify-center h-48">
            <span className="w-6 h-6 border-2 border-vault-muted border-t-vault-accent rounded-full animate-spin" />
          </div>
        )}

        {error && (
          <div className="bg-vault-danger/5 border border-vault-danger/30 rounded-xl p-4 text-vault-danger text-sm">
            {error}
          </div>
        )}

        {report && !loading && (
          <div className="max-w-lg mx-auto space-y-4 fade-in">
            {/* Score ring */}
            <div className="bg-vault-surface border border-vault-border rounded-2xl p-6 flex items-center gap-6">
              <div className="relative w-20 h-20 shrink-0">
                <svg className="w-20 h-20 -rotate-90" viewBox="0 0 80 80">
                  <circle
                    cx="40"
                    cy="40"
                    r="34"
                    fill="none"
                    stroke="#2a2a3a"
                    strokeWidth="7"
                  />
                  <circle
                    cx="40"
                    cy="40"
                    r="34"
                    fill="none"
                    stroke={scoreColor(report.score)}
                    strokeWidth="7"
                    strokeLinecap="round"
                    strokeDasharray={`${2 * Math.PI * 34}`}
                    strokeDashoffset={`${2 * Math.PI * 34 * (1 - report.score / 100)}`}
                    className="transition-all duration-700"
                  />
                </svg>
                <div className="absolute inset-0 flex flex-col items-center justify-center">
                  <span
                    className="text-xl font-bold"
                    style={{ color: scoreColor(report.score) }}
                  >
                    {report.score}
                  </span>
                  <span className="text-xs text-vault-muted">/100</span>
                </div>
              </div>
              <div className="flex-1">
                <p className="text-sm font-semibold text-vault-text mb-1">
                  {report.score >= 80
                    ? t("Excellent")
                    : report.score >= 60
                      ? t("Good")
                      : report.score >= 40
                        ? t("Fair")
                        : t("Needs Work")}
                </p>
                <p className="text-xs text-vault-muted">
                  {t("{count} entries in {tier} tier", {
                    count: report.total_entries,
                    tier: t(TIER_LABELS[tier]),
                  })}
                </p>
                <button
                  onClick={() => load(tier)}
                  className="mt-2 flex items-center gap-1 text-xs text-vault-accent hover:text-vault-accent/80"
                >
                  <IconRefreshCw className="w-3 h-3" /> {t("Refresh")}
                </button>
              </div>
            </div>

            {/* Recommendations */}
            {report.recommendations.length > 0 && (
              <div className="bg-vault-surface border border-vault-border rounded-xl p-4 space-y-2">
                <p className="text-xs text-vault-muted uppercase tracking-widest mb-3">
                  {t("Recommendations")}
                </p>
                {report.recommendations.map((rec, i) => (
                  <div
                    key={i}
                    className="flex items-start gap-2 text-xs text-vault-text"
                  >
                    <span className="w-4 h-4 rounded-full bg-vault-accent/20 text-vault-accent flex items-center justify-center shrink-0 text-xs font-mono mt-0.5">
                      {i + 1}
                    </span>
                    {rec}
                  </div>
                ))}
              </div>
            )}

            {/* Strength distribution */}
            <Section
              title={t("Password Strength")}
              icon={<IconTrendingUp className="w-3.5 h-3.5" />}
            >
              <p className="text-[11px] text-vault-muted mb-3">
                {t("Only login passwords and SSH-key passphrases are scored ({total} of {entries} entries). Notes, folders, identities, and card CVVs are skipped.", {
                  total: report.strength_dist.total,
                  entries: report.total_entries,
                })}
              </p>
              <div className="space-y-2">
                {[
                  {
                    label: "Excellent",
                    value: report.strength_dist.excellent,
                    color: "#00c896",
                  },
                  {
                    label: "Strong",
                    value: report.strength_dist.strong,
                    color: "#4ade80",
                  },
                  {
                    label: "Fair",
                    value: report.strength_dist.fair,
                    color: "#facc15",
                  },
                  {
                    label: "Weak",
                    value: report.strength_dist.weak,
                    color: "#ff8800",
                  },
                  {
                    label: "Very Weak",
                    value: report.strength_dist.very_weak,
                    color: "#ff4444",
                  },
                ].map(({ label, value, color }) => (
                  <div key={label}>
                    <div className="flex justify-between text-xs mb-1">
                      <span style={{ color }}>{t(label)}</span>
                      <span className="text-vault-muted">{value}</span>
                    </div>
                    <div className="h-1.5 bg-vault-card rounded-full overflow-hidden">
                      <div
                        className="h-full rounded-full transition-all duration-500"
                        style={{
                          width:
                            report.strength_dist.total > 0
                              ? `${(value / report.strength_dist.total) * 100}%`
                              : "0%",
                          backgroundColor: color,
                        }}
                      />
                    </div>
                  </div>
                ))}
              </div>
            </Section>

            {/* Reuse */}
            <Section
              title={t("Password Reuse")}
              icon={<IconUsers className="w-3.5 h-3.5" />}
            >
              {report.reused_groups.length === 0 ? (
                <p className="text-xs text-vault-ok">
                  {t("No reused passwords detected.")}
                </p>
              ) : (
                <div className="space-y-2">
                  {report.reused_groups.map((g, i) => (
                    <div
                      key={i}
                      className="bg-vault-card border border-vault-warn/20 rounded-xl p-3"
                    >
                      <p className="text-xs text-vault-warn mb-1">
                        {t("Shared by {count} entries", {
                          count: g.entry_ids.length,
                        })}
                      </p>
                      <p className="text-xs text-vault-muted">
                        {g.entry_titles.join(" · ")}
                      </p>
                    </div>
                  ))}
                </div>
              )}
            </Section>

            {/* Expiry */}
            <Section
              title={t("Password Expiry")}
              icon={<IconClock className="w-3.5 h-3.5" />}
            >
              <div className="grid grid-cols-4 gap-2">
                {[
                  {
                    label: "Expired",
                    value: report.expiry.expired,
                    color: "text-vault-danger",
                  },
                  {
                    label: "Soon",
                    value: report.expiry.expiring_soon,
                    color: "text-vault-warn",
                  },
                  {
                    label: "Healthy",
                    value: report.expiry.healthy,
                    color: "text-vault-ok",
                  },
                  {
                    label: "No Expiry",
                    value: report.expiry.untracked,
                    color: "text-vault-muted",
                  },
                ].map(({ label, value, color }) => (
                  <div
                    key={label}
                    className="bg-vault-card border border-vault-border rounded-xl p-3 text-center"
                  >
                    <p className={`text-lg font-bold ${color}`}>{value}</p>
                    <p className="text-xs text-vault-muted mt-0.5">
                      {t(label)}
                    </p>
                  </div>
                ))}
              </div>
            </Section>
          </div>
        )}
      </div>
    </div>
  );
}

function Section({
  title,
  icon,
  children,
}: {
  title: string;
  icon: React.ReactNode;
  children: React.ReactNode;
}) {
  return (
    <div className="bg-vault-surface border border-vault-border rounded-xl p-4">
      <div className="flex items-center gap-2 text-vault-muted mb-3">
        {icon}
        <p className="text-xs uppercase tracking-widest">{title}</p>
      </div>
      {children}
    </div>
  );
}
