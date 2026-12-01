// German strings for one group of panels. English key, German value.
// Covers FamilyVaultsPanel, ParentalControlsPanel and DuressSuffixPanel.

export const dePanelsD: Record<string, string> = {
  // Family vaults
  Vaults: "Tresore",
  "New vault": "Neuer Tresor",
  "New Vault": "Neuer Tresor",
  "No vaults found.": "Keine Tresore gefunden.",
  active: "aktiv",
  "Each vault is a": "Jeder Tresor ist eine",
  "completely independent": "vollkommen eigenständige",
  "encrypted file with its own master password, auth chain, and Seed B. Switching vaults locks the current one first. Deleting a vault permanently removes the file, make sure you have a backup.":
    "verschlüsselte Datei mit eigenem Master-Passwort, eigener Authentifizierungskette und eigenem Seed B. Beim Wechsel wird der aktuelle Tresor zuerst gesperrt. Das Löschen entfernt die Datei endgültig, sorgen Sie für eine Sicherung.",
  "Switch to this vault": "Zu diesem Tresor wechseln",
  Rename: "Umbenennen",
  "Delete forever?": "Endgültig löschen?",
  Colour: "Farbe",
  "Vault name (e.g. Family, Work, Kids)":
    "Name des Tresors (z. B. Familie, Arbeit, Kinder)",
  "Mark as admin vault": "Als Admin-Tresor markieren",
  "(cosmetic crown badge only)": "(nur ein Kronen-Abzeichen zur Anzeige)",
  "Creating...": "Wird erstellt...",
  "This registers a new vault slot and switches to it. You'll be asked to set up a master password on the next step (the create-vault flow runs automatically).":
    "Damit wird ein neuer Tresor-Platz angelegt und dorthin gewechselt. Im nächsten Schritt legen Sie ein Master-Passwort fest (der Ablauf zum Erstellen startet automatisch).",

  // Parental controls
  "Low (Decoy)": "Niedrig (Köder)",
  "Mid (Daily)": "Mittel (Alltag)",
  "High (Sensitive)": "Hoch (Sensibel)",
  "Could not load access policy":
    "Zugriffsrichtlinie konnte nicht geladen werden",
  "Travel mode is active": "Reisemodus ist aktiv",
  "Hiding: {tiers}": "Verborgen: {tiers}",
  "until {time}": "bis {time}",
  "Turning off...": "Wird ausgeschaltet...",
  "Turn off": "Ausschalten",
  "Allowed hours": "Erlaubte Zeiten",
  to: "bis",
  "Quick PIN": "Schnelle PIN",
  "Set a 4+ digit PIN": "PIN mit mindestens 4 Ziffern festlegen",
  Set: "Setzen",
  "PIN required to view this tier each session.":
    "Für diese Stufe ist in jeder Sitzung eine PIN nötig.",
  "Travel Mode": "Reisemodus",
  "Temporarily hide selected tiers entirely, useful when crossing borders or lending your device.":
    "Verbirgt die gewählten Stufen vorübergehend vollständig. Nützlich an der Grenze oder wenn Sie Ihr Gerät verleihen.",
  "Until I turn it off": "Bis ich es ausschalte",
  "24 hours": "24 Stunden",
  "1 week": "1 Woche",
  "30 days": "30 Tage",
  "Travel mode already active": "Reisemodus ist bereits aktiv",
  "Applying...": "Wird angewendet...",
  "Activate Travel Mode": "Reisemodus aktivieren",

  // Duress word and reveal gesture
  "A secret word that fires no matter where it appears in the unlock field, start, middle, or end. The REST of the input must be your real master password: the word executes your chaos sequence (swaps physically exchange tiers, wipes truly destroy that tier), then the vault opens normally. Nothing on screen looks suspicious.":
    "Ein geheimes Wort, das an jeder Stelle im Entsperrfeld wirkt, am Anfang, in der Mitte oder am Ende. Der Rest der Eingabe muss Ihr echtes Master-Passwort sein. Das Wort löst Ihre Chaos-Sequenz aus (Tauschen vertauscht die Stufen wirklich, Löschen vernichtet die Stufe), danach öffnet sich der Tresor normal. Auf dem Bildschirm wirkt nichts verdächtig.",
  "Duress word rules": "Regeln für das Nötigungswort",
  "Works:": "Geht:",
  "letters and digits only, as one unbroken word,":
    "nur Buchstaben und Ziffern, als ein durchgehendes Wort,",
  "is a valid duress word. Accented and non-Latin letters work too.":
    "ist ein gültiges Nötigungswort. Buchstaben mit Akzent und nicht lateinische Buchstaben gehen ebenfalls.",
  "Rejected:": "Abgelehnt:",
  "any symbol or separator,": "jedes Symbol oder Trennzeichen,",
  "two words": "zwei Wörter",
  "The unlock field is split into words on every character that is not a letter or digit, and only whole words are matched. That is also why the word cannot be one of the words in your real password. Typing it glued inside a larger word like":
    "Das Entsperrfeld wird bei jedem Zeichen, das kein Buchstabe und keine Ziffer ist, in Wörter zerlegt, und nur ganze Wörter werden verglichen. Darum darf das Wort auch nicht in Ihrem echten Passwort vorkommen. Hängen Sie es in ein größeres Wort wie",
  "will not fire it.": "ein, löst es nicht aus.",
  "Tip:": "Tipp:",
  "symbols are still fine in your real password. When triggering, type the duress word separated by spaces (before, after, or both), one adjacent separator is consumed, everything else is kept.":
    "Symbole sind in Ihrem echten Passwort weiterhin erlaubt. Beim Auslösen tippen Sie das Nötigungswort mit Leerzeichen getrennt (davor, danach oder beides). Ein angrenzendes Trennzeichen wird verbraucht, alles andere bleibt erhalten.",
  "Duress word is configured": "Nötigungswort ist eingerichtet",
  "The word itself is never shown again once saved.":
    "Das Wort selbst wird nach dem Speichern nie wieder angezeigt.",
  "Set up duress word": "Nötigungswort einrichten",
  "Replace duress word": "Nötigungswort ersetzen",
  "Current master password": "Aktuelles Master-Passwort",
  "New duress word (single word)": "Neues Nötigungswort (ein Wort)",
  "Symbols and separators aren't allowed, letters and digits only.":
    "Symbole und Trennzeichen sind nicht erlaubt, nur Buchstaben und Ziffern.",
  "At least 3 characters, shorter risks firing by accident while typing.":
    "Mindestens 3 Zeichen, kürzere lösen beim Tippen leicht versehentlich aus.",
  "This word is part of your real password, it would fire on every normal login.":
    "Dieses Wort steckt in Ihrem echten Passwort, es würde bei jeder normalen Anmeldung auslösen.",
  "Valid duress word": "Gültiges Nötigungswort",
  "Confirm word": "Wort wiederholen",
  "Configure Word": "Wort einrichten",
  "Replace Word": "Wort ersetzen",
  "Remove duress word": "Nötigungswort entfernen",
  "Removing this disables the duress word until you set it up again.":
    "Beim Entfernen ist das Nötigungswort aus, bis Sie es neu einrichten.",
  "Yes, remove it": "Ja, entfernen",
  "Enter your current master password.":
    "Geben Sie Ihr aktuelles Master-Passwort ein.",
  "Enter a duress word.": "Geben Sie ein Nötigungswort ein.",
  "Word and confirmation don't match.":
    "Wort und Wiederholung stimmen nicht überein.",
  "The duress word must be a single word, letters and digits only, no spaces or punctuation.":
    "Das Nötigungswort muss ein einzelnes Wort sein, nur Buchstaben und Ziffern, ohne Leerzeichen und Satzzeichen.",
  "Use at least 3 characters, anything shorter may fire by accident during normal typing.":
    "Nehmen Sie mindestens 3 Zeichen, kürzere lösen beim normalen Tippen leicht versehentlich aus.",
  "Your real password contains this word, every normal login would trigger the duress sequence. Choose a different word.":
    "Ihr echtes Passwort enthält dieses Wort, jede normale Anmeldung würde die Chaos-Sequenz auslösen. Wählen Sie ein anderes Wort.",
  "Duress word configured.": "Nötigungswort gespeichert.",
  "Enter your current master password to disable this.":
    "Geben Sie zum Ausschalten Ihr aktuelles Master-Passwort ein.",
  "Duress word removed.": "Nötigungswort entfernt.",

  // Reveal gesture
  "With a gesture configured, a wrong master password no longer shows an error, the app opens a fresh, empty, locked vault and hides the real one (completely untouched on disk). Anyone watching sees a normal empty vault. Entering your secret gesture into the normal unlock field, it looks like just another unlock attempt, brings the real passwords back.":
    "Ist eine Geste eingerichtet, zeigt ein falsches Master-Passwort keinen Fehler mehr: Die App öffnet einen frischen, leeren, gesperrten Tresor und verbirgt den echten (auf der Platte völlig unberührt). Wer zusieht, sieht einen normalen leeren Tresor. Geben Sie Ihre geheime Geste im normalen Entsperrfeld ein, sieht es wie ein weiterer Versuch aus, kommen die echten Passwörter zurück.",
  "Reveal gesture is configured (pattern)":
    "Enthüllungsgeste ist eingerichtet (Muster)",
  "Reveal gesture is configured (phrase)":
    "Enthüllungsgeste ist eingerichtet (Wortfolge)",
  "Reveal gesture is configured (typed)":
    "Enthüllungsgeste ist eingerichtet (getippt)",
  "The gesture itself is never shown again once saved.":
    "Die Geste selbst wird nach dem Speichern nie wieder angezeigt.",
  "Set up reveal gesture": "Enthüllungsgeste einrichten",
  "Replace reveal gesture": "Enthüllungsgeste ersetzen",
  "Drawn pattern": "Gezeichnetes Muster",
  "Typed word": "Getipptes Wort",
  "Secret phrase": "Geheime Wortfolge",
  "A phrase only you would know. Matching ignores case and surrounding spaces.":
    "Eine Wortfolge, die nur Sie kennen. Groß- und Kleinschreibung sowie Leerzeichen am Rand zählen nicht.",
  Gesture: "Geste",
  "Confirm gesture": "Geste wiederholen",
  "Configure Gesture": "Geste einrichten",
  "Replace Gesture": "Geste ersetzen",
  "The gesture cannot be your master password, and cannot contain the duress word, the backend refuses both. Once set, a wrong password opens the empty decoy vault instead of showing an error, so make sure you remember the gesture before relying on it.":
    "Die Geste darf nicht Ihr Master-Passwort sein und das Nötigungswort nicht enthalten, der Kern lehnt beides ab. Danach öffnet ein falsches Passwort den leeren Köder-Tresor statt einer Fehlermeldung. Merken Sie sich die Geste, bevor Sie sich darauf verlassen.",
  "Remove reveal gesture": "Enthüllungsgeste entfernen",
  "Removing this returns wrong passwords to the normal error message.":
    "Beim Entfernen zeigen falsche Passwörter wieder die normale Fehlermeldung.",
  "Draw your gesture on the grid.": "Zeichnen Sie Ihre Geste auf dem Raster.",
  "Enter your gesture.": "Geben Sie Ihre Geste ein.",
  "Gesture and confirmation don't match.":
    "Geste und Wiederholung stimmen nicht überein.",
  "Reveal gesture configured.": "Enthüllungsgeste gespeichert.",
  "Enter your current master password to remove the gesture.":
    "Geben Sie zum Entfernen der Geste Ihr aktuelles Master-Passwort ein.",
  "Reveal gesture removed.": "Enthüllungsgeste entfernt.",
};
