// German strings for one group of panels. English key, German value.

export const dePanelsA: Record<string, string> = {
  // Password generator
  "Password Generator": "Passwort-Generator",
  Random: "Zufällig",
  Diceware: "Diceware",
  PIN: "PIN",
  Pronounceable: "Aussprechbar",
  "Apple Style": "Apple-Stil",
  "History ({count})": "Verlauf ({count})",
  "{bits} bits": "{bits} Bit",
  "Apple-style passwords follow this format:": "Passwörter im Apple-Stil folgen diesem Muster:",
  "Mixed case letters and digits, 3 groups of 6. No options to configure.":
    "Groß- und Kleinbuchstaben sowie Ziffern, drei Gruppen zu je sechs. Keine Optionen einstellbar.",
  "Session history": "Verlauf dieser Sitzung",
  "Cleared when you close the app.": "Wird beim Schließen der App geleert.",
  "Clear history": "Verlauf löschen",
  Length: "Länge",
  Words: "Wörter",
  Separator: "Trennzeichen",
  none: "keins",
  space: "Leerzeichen",
  "Capitalize words": "Wörter groß beginnen",
  "Append digit": "Ziffer anhängen",
  "7,774-word EFF large wordlist, about 12.9 bits per word":
    "EFF-Wortliste mit 7.774 Wörtern, etwa 12,9 Bit pro Wort",
  Digits: "Ziffern",
  "A-Z Uppercase": "A-Z Großbuchstaben",
  "a-z Lowercase": "a-z Kleinbuchstaben",
  "0-9 Numbers": "0-9 Ziffern",
  "!@# Symbols": "!@# Sonderzeichen",
  "Exclude ambiguous (0, O, 1, l, I)": "Mehrdeutige Zeichen ausschließen (0, O, 1, l, I)",
  "Alternating consonant-vowel syllables, easy to say and remember.":
    "Abwechselnd Konsonant und Vokal, leicht zu sprechen und zu merken.",
  "Regenerate password": "Passwort neu erzeugen",
  "Copy password": "Passwort kopieren",

  // Security report
  Low: "Niedrig",
  Mid: "Mittel",
  High: "Hoch",
  Good: "Gut",
  "Needs Work": "Verbesserungsbedarf",
  Refresh: "Aktualisieren",
  Recommendations: "Empfehlungen",
  "Password Strength": "Passwortstärke",
  "Only login passwords and SSH-key passphrases are scored ({total} of {entries} entries). Notes, folders, identities, and card CVVs are skipped.":
    "Bewertet werden nur Login-Passwörter und Passphrasen von SSH-Schlüsseln ({total} von {entries} Einträgen). Notizen, Ordner, Identitäten und Karten-CVVs bleiben außen vor.",
  "Password Reuse": "Mehrfach genutzte Passwörter",
  "No reused passwords detected.": "Keine mehrfach genutzten Passwörter gefunden.",
  "Shared by {count} entries": "Von {count} Einträgen geteilt",
  "{count} entries in {tier} tier": "{count} Einträge in Stufe {tier}",
  Soon: "Bald",
  Healthy: "In Ordnung",
  "No Expiry": "Ohne Ablauf",

  // Import and export
  "Bitwarden JSON, LastPass CSV, Mithrad JSON":
    "Bitwarden JSON, LastPass CSV, Mithrad JSON",
  "Mithrad JSON": "Mithrad JSON",
  "Mithrad JSON, CSV (plaintext, handle with care)":
    "Mithrad JSON, CSV (Klartext, mit Vorsicht behandeln)",
  "Imports are encrypted with the target tier key right away, passwords are never stored in plaintext. TOTP secrets are included where the export provides them.":
    "Importe werden sofort mit dem Schlüssel der Zielstufe verschlüsselt, Passwörter liegen nie im Klartext vor. TOTP-Geheimnisse werden übernommen, wenn der Export sie enthält.",
  "Unencrypted JSON export from Bitwarden": "Unverschlüsselter JSON-Export aus Bitwarden",
  "In Bitwarden: Tools -> Export Vault -> Format: JSON (unencrypted)":
    "In Bitwarden: Tools -> Export Vault -> Format: JSON (unencrypted)",
  "CSV export from the LastPass vault": "CSV-Export aus dem LastPass-Tresor",
  "In LastPass: Account Options -> Advanced -> Export":
    "In LastPass: Account Options -> Advanced -> Export",
  "CSV export from 1Password 7/8 desktop app":
    "CSV-Export aus der 1Password-Desktop-App 7/8",
  "In 1Password: select items -> right-click -> Export -> CSV":
    "In 1Password: Einträge auswählen -> Rechtsklick -> Export -> CSV",
  "Paste the export.data JSON found inside the .1pux file":
    "Fügen Sie das JSON aus export.data innerhalb der .1pux-Datei ein",
  "1PUX is a ZIP, rename it to .zip, extract it, and open export.data in a text editor. Paste its full contents here.":
    "1PUX ist eine ZIP-Datei. Benennen Sie sie in .zip um, entpacken Sie sie und öffnen Sie export.data in einem Texteditor. Fügen Sie den gesamten Inhalt hier ein.",
  "A plain JSON export from another Mithrad vault":
    "Ein einfacher JSON-Export aus einem anderen Mithrad-Tresor",
  "Use File -> Export -> JSON from within Mithrad":
    "Nutzen Sie in Mithrad Datei -> Export -> JSON",
  "Import into tier": "In Stufe importieren",
  "Low (Decoy)": "Niedrig (Köder)",
  "Mid (Daily)": "Mittel (Alltag)",
  "High (Sensitive)": "Hoch (Vertraulich)",
  "Choose file...": "Datei wählen...",
  "Choose import file": "Importdatei wählen",
  Data: "Daten",
  "Importing...": "Wird importiert...",
  "Import into {tier} tier": "In Stufe {tier} importieren",
  "Import complete": "Import abgeschlossen",
  "{count} entries imported": "{count} Einträge importiert",
  "{count} skipped (empty or invalid)": "{count} übersprungen (leer oder ungültig)",
  "Tier to export": "Stufe für den Export",
  Format: "Format",
  "CSV (universal)": "CSV (universell)",
  "Exported files contain plaintext passwords.":
    "Exportierte Dateien enthalten Passwörter im Klartext.",
  "Store or transfer them with extreme care. TOTP secrets are not included in exports.":
    "Bewahren oder übertragen Sie sie mit größter Vorsicht. TOTP-Geheimnisse sind nicht im Export enthalten.",
  "I understand this file will contain": "Mir ist klar, dass diese Datei",
  "plaintext passwords": "Passwörter im Klartext",
  "and I will keep it secure.": "enthält und ich sie sicher aufbewahre.",
  "Export {tier} as {format}": "{tier} als {format} exportieren",
  "Exporting...": "Wird exportiert...",
  "File saved successfully.": "Datei wurde gespeichert.",
  "Save Mithrad export": "Mithrad-Export speichern",

  // Recovery
  "Back to unlock": "Zurück zum Entsperren",
  "Emergency Recovery": "Notfall-Wiederherstellung",
  "Restore access using your emergency shares":
    "Stellen Sie den Zugang mit Ihren Notfall-Anteilen wieder her",
  "No emergency access configured": "Kein Notfallzugang eingerichtet",
  "This vault has no emergency recovery set up. Without the master password there is no way to recover it.":
    "Für diesen Tresor ist keine Notfall-Wiederherstellung eingerichtet. Ohne das Master-Passwort gibt es keinen Weg zurück.",
  "This vault requires": "Dieser Tresor benötigt",
  "{threshold} of {total}": "{threshold} von {total}",
  "shares to recover.": "Anteile zur Wiederherstellung.",
  "Emergency shares": "Notfall-Anteile",
  "Share {number}": "Anteil {number}",
  "Remove share": "Anteil entfernen",
  "Add another share": "Weiteren Anteil hinzufügen",
  "Set a new master password": "Neues Master-Passwort festlegen",
  "New master password": "Neues Master-Passwort",
  "Confirm new password": "Neues Passwort bestätigen",
  "Recovering resets your auth chain to this new password only. Any pattern, extra password, or security question step is removed. You will need to set up emergency access again afterward.":
    "Die Wiederherstellung setzt die Sicherheitskette auf dieses neue Passwort zurück. Muster, Zusatzpasswort und Sicherheitsfrage werden entfernt. Richten Sie den Notfallzugang danach erneut ein.",
  "You need at least {count} shares.": "Sie benötigen mindestens {count} Anteile.",
  "Passwords don't match.": "Die Passwörter stimmen nicht überein.",
  "Recovering...": "Wird wiederhergestellt...",
  "Recover Vault": "Tresor wiederherstellen",

  // Panic wipe and factory reset
  "Global Panic Wipe": "Globale Panik-Löschung",
  "All tiers will be destroyed": "Alle Stufen werden zerstört",
  "This overwrites every entry in every tier three times, then deletes the vault file.":
    "Jeder Eintrag in jeder Stufe wird dreimal überschrieben, danach wird die Tresordatei gelöscht.",
  "Type this to confirm:": "Zur Bestätigung eingeben:",
  "Wipe Everything": "Alles löschen",
  "Wiping...": "Wird gelöscht...",
  "Factory Reset": "Werksreset",
  "Deletes the vault and all its traces": "Löscht den Tresor und alle Spuren",
  "This permanently deletes the current vault file, its duress shadow, and every sync mirror, then takes Mithrad back to the first-launch create-vault screen. Your window and theme preferences are kept.":
    "Die aktuelle Tresordatei, ihr Duress-Schatten und alle Synchronisierungsspiegel werden endgültig gelöscht. Mithrad kehrt zum Einrichtungsbildschirm des ersten Starts zurück. Fenster- und Theme-Einstellungen bleiben erhalten.",
  "Resetting...": "Wird zurückgesetzt...",
  "Delete Everything": "Alles löschen",

  // Tier access block
  "Hidden while traveling": "Im Reisemodus verborgen",
  "This tier is hidden because travel mode is active. Turn off travel mode in Settings to see it again.":
    "Diese Stufe ist verborgen, weil der Reisemodus aktiv ist. Schalten Sie ihn in den Einstellungen aus, um sie wieder zu sehen.",
  "Outside allowed hours": "Außerhalb der erlaubten Zeiten",
  "This tier is only accessible between {start} and {end}.":
    "Diese Stufe ist nur zwischen {start} und {end} zugänglich.",
  "Enter PIN to view this tier": "PIN eingeben, um diese Stufe zu sehen",
  "Incorrect PIN": "Falsche PIN",
  Clear: "Löschen",
  "Delete last digit": "Letzte Ziffer löschen",
  "Checking...": "Wird geprüft...",
  "Unlock Tier": "Stufe entsperren",
};
