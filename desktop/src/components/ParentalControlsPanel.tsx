// src/components/ParentalControlsPanel.tsx
// Manage per-tier access restrictions: daily time windows, quick-PIN gates,
// and travel mode (temporarily hide tiers entirely). These restrictions
// apply WITHIN an already-unlocked vault, see access_policy.rs for the
// full security-boundary explanation.

import { useState, useEffect } from "react";
import {
  IconAlertTriangle,
  IconCheck,
  IconClock,
  IconLock,
  IconPlane,
  IconX,
} from "../lib/icons";
import type { AccessPolicy, Tier, TimeWindow } from "../lib/tauri-bridge";
import * as api from "../lib/tauri-bridge";
import { format } from "date-fns";
import { faIR as faLocale, de as deLocale } from "date-fns/locale";
import { useI18n } from "../lib/i18n";

const TIER_LABELS: Record<Tier, string> = {
  low: "Low (Decoy)",
  mid: "Mid (Daily)",
  high: "High (Sensitive)",
};
const TIER_ORDER: Tier[] = ["low", "mid", "high"];

function minuteToTimeStr(m: number): string {
  const h = Math.floor(m / 60)
    .toString()
    .padStart(2, "0");
  const mm = (m % 60).toString().padStart(2, "0");
  return `${h}:${mm}`;
}
function timeStrToMinute(s: string): number {
  const [h, m] = s.split(":").map(Number);
  return (h || 0) * 60 + (m || 0);
}

export default function ParentalControlsPanel() {
  const { t } = useI18n();
  const [policy, setPolicy] = useState<AccessPolicy | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const load = () => {
    setLoading(true);
    api
      .getAccessPolicy()
      .then(setPolicy)
      .catch((e) => setError(String(e)))
      .finally(() => setLoading(false));
  };
  useEffect(load, []);

  if (loading) {
    return (
      <div className="flex justify-center py-8">
        <span className="w-5 h-5 border-2 border-vault-muted border-t-vault-accent rounded-full animate-spin" />
      </div>
    );
  }

  if (error || !policy) {
    return (
      <div
        className="flex items-center gap-2 text-xs text-vault-danger bg-vault-danger/5
 border border-vault-danger/20 rounded-xl px-3 py-2"
      >
        <IconAlertTriangle className="w-3.5 h-3.5 shrink-0" />{" "}
        {error ?? t("Could not load access policy")}
      </div>
    );
  }

  const travelActive = policy.tiers.some((t) => t.travel_hidden);

  return (
    <div className="space-y-4 fade-in">
      {travelActive && <TravelModeBanner policy={policy} onCleared={load} />}

      {TIER_ORDER.map((tier, i) => (
        <TierPolicyCard
          key={tier}
          tier={tier}
          policy={policy.tiers[i]}
          onChanged={load}
        />
      ))}

      <TravelModeSetup onApplied={load} disabled={travelActive} />
    </div>
  );
}

function TravelModeBanner({
  policy,
  onCleared,
}: {
  policy: AccessPolicy;
  onCleared: () => void;
}) {
  const [clearing, setClearing] = useState(false);
  const { lang, t } = useI18n();
  const hiddenTiers = TIER_ORDER.filter(
    (_, i) => policy.tiers[i].travel_hidden,
  );

  const dateLocale =
    lang === "fa" ? faLocale : lang === "de" ? deLocale : undefined;

  const clear = async () => {
    setClearing(true);
    try {
      await api.clearTravelMode();
      onCleared();
    } catch {}
    setClearing(false);
  };

  return (
    <div className="flex items-center gap-3 bg-vault-accent/5 border border-vault-accent/30 rounded-xl px-4 py-3">
      <IconPlane className="w-5 h-5 text-vault-accent shrink-0" />
      <div className="flex-1">
        <p className="text-sm text-vault-text font-medium">
          {t("Travel mode is active")}
        </p>
        <p className="text-xs text-vault-muted">
          {t("Hiding: {tiers}", {
            tiers: hiddenTiers.map((tier) => t(TIER_LABELS[tier])).join(", "),
          })}
          {policy.travel_mode_until && (
            <>
              {" "}
              ·{" "}
              {t("until {time}", {
                time: format(
                  new Date(policy.travel_mode_until * 1000),
                  "PPpp",
                  { locale: dateLocale },
                ),
              })}
            </>
          )}
        </p>
      </div>
      <button
        onClick={clear}
        disabled={clearing}
        className="text-xs text-vault-accent border border-vault-accent/30 hover:bg-vault-accent/10
 rounded-lg px-3 py-1.5 transition-colors disabled:opacity-40"
      >
        {clearing ? t("Turning off...") : t("Turn off")}
      </button>
    </div>
  );
}

function TierPolicyCard({
  tier,
  policy,
  onChanged,
}: {
  tier: Tier;
  policy: AccessPolicy["tiers"][number];
  onChanged: () => void;
}) {
  const { t } = useI18n();
  const [windowEnabled, setWindowEnabled] = useState(!!policy.time_window);
  const [start, setStart] = useState(
    policy.time_window
      ? minuteToTimeStr(policy.time_window.start_minute)
      : "08:00",
  );
  const [end, setEnd] = useState(
    policy.time_window
      ? minuteToTimeStr(policy.time_window.end_minute)
      : "20:00",
  );
  const [savingWindow, setSavingWindow] = useState(false);

  const [pinEnabled, setPinEnabled] = useState(!!policy.pin_hash);
  const [pin, setPin] = useState("");
  const [savingPin, setSavingPin] = useState(false);
  const [pinSaved, setPinSaved] = useState(false);

  const saveWindow = async (enabled: boolean) => {
    setSavingWindow(true);
    try {
      const w: TimeWindow | null = enabled
        ? {
            start_minute: timeStrToMinute(start),
            end_minute: timeStrToMinute(end),
          }
        : null;
      await api.setTierTimeWindow(tier, w);
      setWindowEnabled(enabled);
      onChanged();
    } catch {}
    setSavingWindow(false);
  };

  const savePin = async () => {
    if (pin.length < 4) return;
    setSavingPin(true);
    try {
      await api.setTierPin(tier, pin);
      setPinEnabled(true);
      setPin("");
      setPinSaved(true);
      onChanged();
      setTimeout(() => setPinSaved(false), 1500);
    } catch {}
    setSavingPin(false);
  };

  const clearPin = async () => {
    setSavingPin(true);
    try {
      await api.setTierPin(tier, null);
      setPinEnabled(false);
      onChanged();
    } catch {}
    setSavingPin(false);
  };

  return (
    <div className="bg-vault-surface border border-vault-border rounded-2xl overflow-hidden">
      <div className="px-4 py-2.5 border-b border-vault-border">
        <p className="text-xs font-semibold text-vault-muted uppercase tracking-widest">
          {t(TIER_LABELS[tier])}
        </p>
      </div>

      {/* Time window */}
      <div className="px-4 py-3 border-b border-vault-border space-y-2">
        <div className="flex items-center justify-between">
          <div className="flex items-center gap-2">
            <IconClock className="w-3.5 h-3.5 text-vault-muted" />
            <p className="text-sm text-vault-text">{t("Allowed hours")}</p>
          </div>
          <Toggle
            value={windowEnabled}
            onChange={saveWindow}
            disabled={savingWindow}
          />
        </div>
        {windowEnabled && (
          <div className="flex items-center gap-2 ps-6">
            <input
              type="time"
              value={start}
              onChange={(e) => setStart(e.target.value)}
              onBlur={() => saveWindow(true)}
              className="bg-vault-card border border-vault-border rounded-lg px-2 py-1 text-xs text-vault-text"
            />
            <span className="text-xs text-vault-muted">{t("to")}</span>
            <input
              type="time"
              value={end}
              onChange={(e) => setEnd(e.target.value)}
              onBlur={() => saveWindow(true)}
              className="bg-vault-card border border-vault-border rounded-lg px-2 py-1 text-xs text-vault-text"
            />
          </div>
        )}
      </div>

      {/* PIN gate */}
      <div className="px-4 py-3 space-y-2">
        <div className="flex items-center justify-between">
          <div className="flex items-center gap-2">
            <IconLock className="w-3.5 h-3.5 text-vault-muted" />
            <p className="text-sm text-vault-text">{t("Quick PIN")}</p>
          </div>
          {pinEnabled && (
            <button
              onClick={clearPin}
              disabled={savingPin}
              className="text-xs text-vault-muted hover:text-vault-danger transition-colors"
            >
              {t("Remove")}
            </button>
          )}
        </div>
        {!pinEnabled ? (
          <div className="flex items-center gap-2 ps-6">
            <input
              type="password"
              inputMode="numeric"
              value={pin}
              onChange={(e) => setPin(e.target.value)}
              placeholder={t("Set a 4+ digit PIN")}
              maxLength={12}
              className="flex-1 bg-vault-card border border-vault-border rounded-lg px-3 py-1.5
 text-xs text-vault-text focus:border-vault-accent focus:outline-none"
            />
            <button
              onClick={savePin}
              disabled={pin.length < 4 || savingPin}
              className="text-xs text-vault-accent border border-vault-accent/30 hover:bg-vault-accent/10
 rounded-lg px-3 py-1.5 transition-colors disabled:opacity-40"
            >
              {pinSaved ? <IconCheck className="w-3.5 h-3.5" /> : t("Set")}
            </button>
          </div>
        ) : (
          <p className="text-xs text-vault-muted ps-6">
            {t("PIN required to view this tier each session.")}
          </p>
        )}
      </div>
    </div>
  );
}

function TravelModeSetup({
  onApplied,
  disabled,
}: {
  onApplied: () => void;
  disabled: boolean;
}) {
  const [selected, setSelected] = useState<Set<Tier>>(new Set(["high"]));
  const { t } = useI18n();
  const [duration, setDuration] = useState<"manual" | "24" | "168" | "720">(
    "manual",
  );
  const [applying, setApplying] = useState(false);

  const toggle = (t: Tier) =>
    setSelected((prev) => {
      const n = new Set(prev);
      n.has(t) ? n.delete(t) : n.add(t);
      return n;
    });

  const apply = async () => {
    if (selected.size === 0) return;
    setApplying(true);
    try {
      const hours = duration === "manual" ? null : Number(duration);
      await api.setTravelMode(Array.from(selected), hours);
      onApplied();
    } catch {}
    setApplying(false);
  };

  return (
    <div className="bg-vault-surface border border-vault-border rounded-2xl p-4 space-y-3">
      <div className="flex items-center gap-2">
        <IconPlane className="w-4 h-4 text-vault-muted" />
        <p className="text-sm font-medium text-vault-text">{t("Travel Mode")}</p>
      </div>
      <p className="text-xs text-vault-muted">
        {t(
          "Temporarily hide selected tiers entirely, useful when crossing borders or lending your device.",
        )}
      </p>

      <div className="flex gap-2">
        {TIER_ORDER.map((tier) => (
          <button
            key={tier}
            onClick={() => toggle(tier)}
            disabled={disabled}
            className={`flex-1 rounded-xl border py-2 text-xs transition-all
 ${
   selected.has(tier)
     ? "border-vault-accent/60 bg-vault-accent/5 text-vault-accent"
     : "border-vault-border text-vault-muted hover:text-vault-text"
 }
 disabled:opacity-40`}
          >
            {t(TIER_LABELS[tier])}
          </button>
        ))}
      </div>

      <div className="flex gap-2">
        {(
          [
            ["manual", "Until I turn it off"],
            ["24", "24 hours"],
            ["168", "1 week"],
            ["720", "30 days"],
          ] as const
        ).map(([val, label]) => (
          <button
            key={val}
            onClick={() => setDuration(val)}
            disabled={disabled}
            className={`flex-1 rounded-lg border py-1.5 text-xs transition-all
 ${
   duration === val
     ? "border-vault-accent/60 bg-vault-accent/5 text-vault-accent"
     : "border-vault-border text-vault-muted hover:text-vault-text"
 }
 disabled:opacity-40`}
          >
            {t(label)}
          </button>
        ))}
      </div>

      <button
        onClick={apply}
        disabled={disabled || applying || selected.size === 0}
        className="w-full bg-vault-accent/10 border border-vault-accent/30 text-vault-accent
 rounded-xl py-2 text-sm font-medium hover:bg-vault-accent/20 transition-colors
 disabled:opacity-40"
      >
        {disabled
          ? t("Travel mode already active")
          : applying
            ? t("Applying...")
            : t("Activate Travel Mode")}
      </button>
    </div>
  );
}

function Toggle({
  value,
  onChange,
  disabled,
}: {
  value: boolean;
  onChange: (v: boolean) => void;
  disabled?: boolean;
}) {
  return (
    <button
      onClick={() => onChange(!value)}
      disabled={disabled}
      className={`w-10 h-5 rounded-full border-2 transition-colors relative shrink-0 disabled:opacity-40
 ${value ? "bg-vault-accent border-vault-accent" : "bg-vault-card border-vault-border"}`}
    >
      <div
        className={`w-3.5 h-3.5 rounded-full bg-white absolute top-0.5 transition-transform
 ${value ? "translate-x-4 rtl:-translate-x-4" : "translate-x-0.5 rtl:-translate-x-0.5"}`}
      />
    </button>
  );
}
