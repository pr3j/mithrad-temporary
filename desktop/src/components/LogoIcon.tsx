import { useTheme } from "../hooks/useTheme";

interface LogoIconProps {
  className?: string; // optional extra styling
}

export function LogoIcon({ className = "w-5 h-5 object-contain" }) {
  const { isDark } = useTheme();
  // Force re‑render when theme changes by using a key on the img itself
  // One logo for every theme since the rebrand, the transparent mark reads
  // fine on both light and dark backgrounds.
  const src = "/icon.png";
  return (
    <img
      key={isDark ? "dark" : "light"}
      src={src}
      alt="Mithrad logo"
      className={className}
    />
  );
}
