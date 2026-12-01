// src/components/PatternInput.tsx
// Android-style 3x3 pattern lock. Dots are indexed 0-8 left-to-right,
// top-to-bottom:
// 0 1 2
// 3 4 5
// 6 7 8
// The user drags (mouse or touch) across dots to connect them. The result
// is a string of the connected dot indices in order, e.g. "0148", this is
// exactly what's sent to add_pattern_step / verified against in unlock.
// Minimum 4 dots required (enforced both here and in Rust).

import { useRef, useState, useCallback, useEffect } from "react";
import { IconCheck, IconRotateCcw } from "../lib/icons";
import { useI18n } from "../lib/i18n";

interface Props {
  /** Called with the normalised pattern string whenever a drag completes. */
  onChange: (pattern: string) => void;
  /** Optional: show a "confirm" pass, draws once, then must redraw the same
   * pattern to confirm (used when setting up a NEW pattern). */
  confirmMode?: boolean;
  /** Called only in confirmMode once the two drawings match. */
  onConfirmed?: (pattern: string) => void;
  size?: number; // px, default 240
}

const GRID = [0, 1, 2, 3, 4, 5, 6, 7, 8];
const COLS = 3;

export default function PatternInput({
  onChange,
  confirmMode = false,
  onConfirmed,
  size = 240,
}: Props) {
  const { t } = useI18n();
  const containerRef = useRef<HTMLDivElement>(null);
  const [path, setPath] = useState<number[]>([]);
  const [dragging, setDragging] = useState(false);
  const [firstPass, setFirstPass] = useState<string | null>(null);
  const [mismatch, setMismatch] = useState(false);
  const [confirmed, setConfirmed] = useState(false);

  const dotPositions = useRef<{ x: number; y: number }[]>([]);

  // Compute dot pixel centres once mounted / on resize
  useEffect(() => {
    const el = containerRef.current;
    if (!el) return;
    const rect = el.getBoundingClientRect();
    const cell = rect.width / COLS;
    dotPositions.current = GRID.map((i) => {
      const col = i % COLS;
      const row = Math.floor(i / COLS);
      return { x: cell * col + cell / 2, y: cell * row + cell / 2 };
    });
  }, [size]);

  const dotAt = useCallback(
    (clientX: number, clientY: number): number | null => {
      const el = containerRef.current;
      if (!el) return null;
      const rect = el.getBoundingClientRect();
      const x = clientX - rect.left;
      const y = clientY - rect.top;
      const threshold = (rect.width / COLS) * 0.38;

      for (let i = 0; i < dotPositions.current.length; i++) {
        const d = dotPositions.current[i];
        const dist = Math.hypot(x - d.x, y - d.y);
        if (dist < threshold) return i;
      }
      return null;
    },
    [],
  );

  const startDrag = (clientX: number, clientY: number) => {
    const dot = dotAt(clientX, clientY);
    setMismatch(false);
    if (dot !== null) {
      setDragging(true);
      setPath([dot]);
    }
  };

  const moveDrag = (clientX: number, clientY: number) => {
    if (!dragging) return;
    const dot = dotAt(clientX, clientY);
    if (dot !== null) {
      setPath((prev) => (prev.includes(dot) ? prev : [...prev, dot]));
    }
  };

  const endDrag = () => {
    if (!dragging) return;
    setDragging(false);

    if (path.length < 4) {
      // Too short, reject and reset
      setPath([]);
      return;
    }

    const patternStr = path.join("");

    if (!confirmMode) {
      onChange(patternStr);
      return;
    }

    // Confirm mode: first pass stores it, second pass must match
    if (firstPass === null) {
      setFirstPass(patternStr);
      setTimeout(() => setPath([]), 350);
    } else if (patternStr === firstPass) {
      setConfirmed(true);
      onConfirmed?.(patternStr);
    } else {
      setMismatch(true);
      setFirstPass(null);
      setTimeout(() => {
        setPath([]);
        setMismatch(false);
      }, 600);
    }
  };

  const reset = () => {
    setPath([]);
    setFirstPass(null);
    setMismatch(false);
    setConfirmed(false);
  };

  // Build SVG line segments between consecutive dots in path
  const lines = path.slice(1).map((dot, i) => {
    const from = dotPositions.current[path[i]];
    const to = dotPositions.current[dot];
    return { from, to };
  });

  const lineColor = mismatch
    ? "var(--vault-danger)"
    : confirmed
      ? "var(--vault-ok)"
      : "var(--vault-accent)";

  return (
    <div className="flex flex-col items-center gap-3 select-none">
      <div
        ref={containerRef}
        style={{ width: size, height: size }}
        className="relative touch-none"
        onMouseDown={(e) => startDrag(e.clientX, e.clientY)}
        onMouseMove={(e) => moveDrag(e.clientX, e.clientY)}
        onMouseUp={endDrag}
        onMouseLeave={() => dragging && endDrag()}
        onTouchStart={(e) => {
          const t = e.touches[0];
          startDrag(t.clientX, t.clientY);
        }}
        onTouchMove={(e) => {
          const t = e.touches[0];
          moveDrag(t.clientX, t.clientY);
        }}
        onTouchEnd={endDrag}
      >
        <svg
          className="absolute inset-0 w-full h-full pointer-events-none"
          viewBox={`0 0 ${size} ${size}`}
        >
          {lines.map(
            (l, i) =>
              l.from &&
              l.to && (
                <line
                  key={i}
                  x1={l.from.x}
                  y1={l.from.y}
                  x2={l.to.x}
                  y2={l.to.y}
                  stroke={lineColor}
                  strokeWidth={3}
                  strokeLinecap="round"
                  opacity={0.85}
                />
              ),
          )}
        </svg>

        {GRID.map((i) => {
          const active = path.includes(i);
          const pos = dotPositions.current[i] ?? { x: 0, y: 0 };
          return (
            <div
              key={i}
              style={{ left: pos.x, top: pos.y }}
              className="absolute -translate-x-1/2 -translate-y-1/2 pointer-events-none"
            >
              <div
                className={`rounded-full transition-all duration-150
 ${active ? "w-4 h-4" : "w-3 h-3"}`}
                style={{
                  background: active ? lineColor : "var(--vault-border)",
                  boxShadow: active
                    ? `0 0 0 6px ${mismatch ? "rgba(220,53,69,0.15)" : confirmed ? "rgba(0,200,150,0.15)" : "rgba(212,178,106,0.15)"}`
                    : "none",
                }}
              />
            </div>
          );
        })}
      </div>

      <div className="flex items-center gap-3 text-xs">
        {confirmMode && firstPass !== null && !confirmed && (
          <span className="text-vault-muted">
            {t("Draw the same pattern again to confirm")}
          </span>
        )}
        {mismatch && (
          <span className="text-vault-danger">
            {t("Patterns did not match, try again")}
          </span>
        )}
        {confirmed && (
          <span className="text-vault-ok flex items-center gap-1">
            <IconCheck className="w-3.5 h-3.5" /> {t("Pattern confirmed")}
          </span>
        )}
        <button
          onClick={reset}
          className="text-vault-muted hover:text-vault-text flex items-center gap-1 transition-colors"
        >
          <IconRotateCcw className="w-3 h-3" /> {t("Reset")}
        </button>
      </div>
    </div>
  );
}
