// src/components/NumberInput.tsx
// Text input for whole numbers that lets the user type freely and only
// clamps on blur/Enter. Clamping every keystroke turns "1" into the
// minimum before the next digit arrives, so typing 128 became 428.

import { useEffect, useState } from "react";

interface Props {
  value: number;
  onCommit: (value: number) => void;
  min: number;
  max: number;
  className?: string;
  ariaLabel?: string;
  disabled?: boolean;
}

export default function NumberInput({
  value,
  onCommit,
  min,
  max,
  className,
  ariaLabel,
  disabled,
}: Props) {
  const [draft, setDraft] = useState(String(value));
  const [focused, setFocused] = useState(false);

  useEffect(() => {
    if (!focused) setDraft(String(value));
  }, [value, focused]);

  const commit = () => {
    if (draft.trim() === "") {
      setDraft(String(value));
      return;
    }
    const parsed = Math.trunc(Number(draft));
    const next = Number.isFinite(parsed)
      ? Math.max(min, Math.min(max, parsed))
      : value;
    setDraft(String(next));
    if (next !== value) onCommit(next);
  };

  return (
    <input
      type="text"
      inputMode="numeric"
      pattern="[0-9]*"
      value={draft}
      disabled={disabled}
      aria-label={ariaLabel}
      onFocus={() => setFocused(true)}
      onChange={(e) => setDraft(e.target.value.replace(/[^0-9]/g, ""))}
      onBlur={() => {
        setFocused(false);
        commit();
      }}
      onKeyDown={(e) => {
        if (e.key === "Enter") e.currentTarget.blur();
      }}
      className={className}
    />
  );
}
