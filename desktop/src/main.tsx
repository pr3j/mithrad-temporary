import React from "react";
import ReactDOM from "react-dom/client";
import App from "./App";
import "./index.css";
import { I18nProvider, applyLangToDocument, readStoredLang } from "./lib/i18n";
import { restoreActiveTheme } from "./lib/theme-studio";

// Apply the saved theme and language before the first paint so there is no
// flash of the default look.
applyLangToDocument(readStoredLang());
restoreActiveTheme();

ReactDOM.createRoot(document.getElementById("root")!).render(
  <React.StrictMode>
    <I18nProvider>
      <App />
    </I18nProvider>
  </React.StrictMode>,
);

