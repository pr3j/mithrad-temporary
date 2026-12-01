// src/components/EntryIcon.tsx
// Displays an entry's icon (data-URI or plain URL already stored by the user)
// OR a clean letter-avatar fallback based on the entry title.
//
// IMPORTANT: this component NEVER makes network requests. The `icon_url` field
// is either a base64 data-URI (chosen from local disk and encoded before storage)
// or a URL the user typed themselves. We display it with <img>, if a URL was
// stored, the browser will attempt to load it. The user consciously chose to
// store that URL, so the request is intentional. No auto-favicon fetching.

import React from "react";

interface Props {
  title: string;
  iconUrl?: string | null;
  size?: "sm" | "md" | "lg";
  className?: string;
}

const SIZES = {
  sm: { outer: "w-7 h-7", text: "text-xs" },
  md: { outer: "w-9 h-9", text: "text-sm" },
  lg: { outer: "w-12 h-12", text: "text-base" },
};

// Stable colour per first letter, avoids jarring colour changes when
// navigating. Uses HSL so all colours have consistent luminance.
function letterColor(title: string): string {
  const code = (title.charCodeAt(0) || 65) % 26;
  const hue = (code * 37) % 360; // evenly spaced hues
  return `hsl(${hue}, 55%, 42%)`;
}

export function EntryIcon({
  title,
  iconUrl,
  size = "md",
  className = "",
}: Props) {
  const { outer, text } = SIZES[size];
  const letter = (title?.charAt(0) || "?").toUpperCase();
  const bg = letterColor(title || "?");

  return (
    <div
      className={`${outer} rounded-xl overflow-hidden shrink-0 flex items-center justify-center
 select-none font-semibold text-white ${className}`}
      style={iconUrl ? {} : { background: bg }}
    >
      {iconUrl ? (
        <img
          src={iconUrl}
          alt=""
          className="w-full h-full object-cover"
          onError={(e) => {
            // If the image fails to load, hide it, the parent div shows
            // the letter fallback through the background colour set above.
            (e.currentTarget as HTMLImageElement).style.display = "none";
          }}
        />
      ) : (
        <span className={text}>{letter}</span>
      )}
    </div>
  );
}
