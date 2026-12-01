/** @type {import('tailwindcss').Config} */
export default {
  content: ["./index.html", "./src/**/*.{ts,tsx}"],
  darkMode: 'class',
  theme: {
    extend: {
      colors: {
        vault: {
          bg:      "var(--vault-bg)",
          surface: "var(--vault-surface)",
          card:    "var(--vault-card)",
          border:  "var(--vault-border)",
          text:    "var(--vault-text)",
          muted:   "var(--vault-muted)",
          accent:  "var(--vault-accent)",
          accent2: "var(--vault-accent2)",
          danger:  "var(--vault-danger)",
          warn:    "var(--vault-warn)",
          ok:      "var(--vault-ok)",
          low:     "var(--vault-low)",
          mid:     "var(--vault-mid)",
          high:    "var(--vault-high)",
        },
      },
      backgroundImage: {
        'theme-gradient': `linear-gradient(135deg, var(--gradient-start) 0%, var(--gradient-end) 100%)`,
      },
    },
  },
  plugins: [],
};
