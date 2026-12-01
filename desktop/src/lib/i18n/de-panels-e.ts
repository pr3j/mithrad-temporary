// German strings for one group of panels. English key, German value.

export const dePanelsE: Record<string, string> = {
  "Recovery needs the threshold number of shares together. Fewer than that reveal nothing, even combined.":
    "Für die Wiederherstellung brauchen Sie die Mindestzahl an Anteilen. Weniger davon verraten nichts, auch nicht zusammen.",

  // Security chain
  Pattern: "Muster",
  "Security Question": "Sicherheitsfrage",
  "Security Q&A": "Sicherheitsfrage",
  "Add {kind} Step": "{kind}-Schritt hinzufügen",
  "Every step below must be answered correctly, in order, before the vault unlocks. A wrong answer at any step gives the same generic error, it never reveals which step failed.":
    "Jeder Schritt unten muss der Reihe nach richtig beantwortet werden, bevor der Tresor sich öffnet. Eine falsche Antwort liefert bei jedem Schritt dieselbe allgemeine Fehlermeldung und verrät nicht, welcher Schritt fehlgeschlagen ist.",
  "This is your master password. Change it from Change Master Password.":
    "Das ist Ihr Master-Passwort. Ändern Sie es über Master-Passwort ändern.",
  "Password must be at least 4 characters":
    "Das Passwort braucht mindestens 4 Zeichen",
  "Draw and confirm a pattern first":
    "Zeichnen und bestätigen Sie zuerst ein Muster",
  "Question and answer are required": "Frage und Antwort sind nötig",
  "New extra password": "Neues zusätzliches Passwort",
  "Question, for example: what was your first pet's name?":
    "Frage, zum Beispiel: Wie hieß Ihr erstes Haustier?",
  Answer: "Antwort",
  "Answers ignore case and extra spaces, but otherwise must match exactly.":
    "Bei Antworten zählen Groß- und Kleinschreibung nicht, zusätzliche Leerzeichen werden ignoriert. Sonst muss alles genau passen.",
  "Add Step": "Schritt hinzufügen",

  // Emergency access
  "The threshold must be at least 2 and no more than the total shares.":
    "Die Mindestzahl muss mindestens 2 betragen und darf die Gesamtzahl der Anteile nicht überschreiten.",
  "Share {n} of {total}: {share}": "Anteil {n} von {total}: {share}",
  "Emergency access splits a recovery key into several shares using Shamir's Secret Sharing. Give shares to trusted people or store them in separate safe places.":
    "Der Notfallzugriff teilt einen Wiederherstellungsschlüssel mit Shamirs Secret Sharing in mehrere Anteile. Geben Sie Anteile an vertrauenswürdige Personen oder lagern Sie sie an getrennten sicheren Orten.",
  "Recovery needs the": "Wiederherstellung braucht die",
  threshold: "Mindestzahl",
  "number of shares together. Fewer than that reveal nothing at all, even combined.":
    "Anteile zusammen. Weniger davon verraten gar nichts, auch nicht zusammen.",
  "Emergency access is active": "Notfallzugriff ist aktiv",
  "{threshold} of {total} shares required to recover":
    "{threshold} von {total} Anteilen zum Wiederherstellen nötig",
  "Save these shares now, they will not be shown again":
    "Speichern Sie diese Anteile jetzt, sie werden nicht erneut angezeigt",
  "Share {n}": "Anteil {n}",
  "Download all shares as .txt": "Alle Anteile als .txt herunterladen",
  "Hand these {total} shares to different trusted people or keep them in different places. Any {threshold} of them together can recover this vault.":
    "Geben Sie diese {total} Anteile an verschiedene vertrauenswürdige Personen oder bewahren Sie sie an verschiedenen Orten auf. Beliebige {threshold} davon zusammen stellen diesen Tresor wieder her.",
  "Done, I have saved them": "Fertig, ich habe sie gespeichert",
  "Replace emergency access": "Notfallzugriff ersetzen",
  "Set up emergency access": "Notfallzugriff einrichten",
  "Total shares": "Anteile gesamt",
  "Required to recover": "Zum Wiederherstellen nötig",
  "Replace Shares": "Anteile ersetzen",
  "Generate Shares": "Anteile erzeugen",
  "Disable emergency access": "Notfallzugriff deaktivieren",
  "Disable emergency access?": "Notfallzugriff deaktivieren?",
  "Yes, disable": "Ja, deaktivieren",

  // Theme studio
  Vault: "Tresor",
  // Theme studio token groups
  Backgrounds: "Hintergründe",
  "Page background": "Seitenhintergrund",
  "Outermost background": "Äußerster Hintergrund",
  "Header, sidebar, sheet": "Kopfzeile, Seitenleiste, Panel",
  "Cards and inputs": "Karten und Eingabefelder",
  "Entry cards, fields": "Eintragskarten, Felder",
  Borders: "Rahmen",
  "Dividers and outlines": "Trenner und Umrisse",
  Text: "Text",
  "Muted text": "Gedämpfter Text",
  "Labels and timestamps": "Beschriftungen und Zeitangaben",
  "Text on accent": "Text auf Akzent",
  "Primary button labels": "Beschriftung der Hauptschaltfläche",
  "Accent and status": "Akzent und Status",
  Accent: "Akzent",
  Warning: "Warnung",
  Success: "Erfolg",
  Gradient: "Verlauf",
  "Gradient end": "Verlaufsende",
};
