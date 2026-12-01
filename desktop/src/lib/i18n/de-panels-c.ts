// German strings for one group of panels. English key, German value.

export const dePanelsC: Record<string, string> = {
  // Backups panel
  "Backups wrap your entire vault file in an extra encryption layer keyed by Seed B (shown once when you created this vault), completely independent of your master password. Restoring requires Seed B, plus whatever password/auth-chain was active when the backup was taken.":
    "Sicherungen legen eine zusätzliche Verschlüsselungsschicht um die gesamte Tresordatei. Der Schlüssel stammt aus Seed B, der einmalig beim Anlegen des Tresors angezeigt wurde, und ist unabhängig vom Master-Passwort. Für die Wiederherstellung brauchen Sie Seed B und das Passwort bzw. die Sicherheitskette, die beim Erstellen der Sicherung aktiv war.",
  "Choose backup folder": "Sicherungsordner wählen",
  "Backup saved: {file}": "Sicherung gespeichert: {file}",
  "Scheduled backups": "Geplante Sicherungen",
  "Automatically run when the vault is unlocked and due":
    "Läuft automatisch, wenn der Tresor entsperrt ist und der Termin ansteht",
  Frequency: "Häufigkeit",
  Daily: "Täglich",
  Weekly: "Wöchentlich",
  Monthly: "Monatlich",
  "Backup folder": "Sicherungsordner",
  "Choose a folder...": "Ordner wählen...",
  "Keep at most": "Höchstens behalten",
  "backups (oldest pruned first)": "Sicherungen (älteste zuerst entfernt)",
  "Last backup: {date}": "Letzte Sicherung: {date}",
  "Backing up...": "Sicherung läuft...",
  "Run Backup Now": "Jetzt sichern",
  "Choose a backup folder first": "Wählen Sie zuerst einen Sicherungsordner",
  "Backups ({count})": "Sicherungen ({count})",
  "Restore from a backup file": "Aus einer Sicherungsdatei wiederherstellen",
  "Choose backup file": "Sicherungsdatei wählen",
  "Vault restored": "Tresor wiederhergestellt",
  "Lock and unlock the app to use the restored vault, it now requires the password/auth-chain from when this backup was taken.":
    "Sperren Sie die App und öffnen Sie sie erneut, um den wiederhergestellten Tresor zu nutzen. Er verlangt jetzt das Passwort bzw. die Sicherheitskette vom Zeitpunkt dieser Sicherung.",
  "This overwrites your live vault file with the chosen backup":
    "Damit wird Ihre aktive Tresordatei durch die gewählte Sicherung ersetzt",
  "Choose backup file...": "Sicherungsdatei wählen...",
  "Seed B (shown once at vault creation)":
    "Seed B (einmalig beim Anlegen des Tresors angezeigt)",
  "Restoring...": "Wird wiederhergestellt...",

  // Sync panel
  "No pending changes.": "Keine ausstehenden Änderungen.",
  "1 pending change": "1 ausstehende Änderung",
  "{count} pending changes": "{count} ausstehende Änderungen",
  "Choose an admin passphrase of at least 8 characters.":
    "Wählen Sie eine Admin-Passphrase mit mindestens 8 Zeichen.",
  "Passphrases don't match.": "Die Passphrasen stimmen nicht überein.",
  "This device isn't set up for sync yet.":
    "Dieses Gerät ist noch nicht für die Synchronisierung eingerichtet.",
  "Only one device in a family should be the sync admin: the one that reviews and approves changes other paired devices propose. Set this device up as the admin only if that is the role you want it to have. Otherwise leave this alone and set it up on the device that should be the admin.":
    "Pro Familie sollte nur ein Gerät der Sync-Admin sein: das Gerät, das die Änderungen gekoppelter Geräte prüft und freigibt. Richten Sie dieses Gerät nur dann als Admin ein, wenn es diese Rolle haben soll. Andernfalls lassen Sie es hier und richten stattdessen das vorgesehene Gerät ein.",
  "Set up this device as the admin": "Dieses Gerät als Admin einrichten",
  "Admin passphrase (separate from your vault password)":
    "Admin-Passphrase (getrennt vom Tresor-Passwort)",
  "Confirm passphrase": "Passphrase bestätigen",
  "Setting up...": "Wird eingerichtet...",
  "Set Up Admin": "Admin einrichten",
  "Enter the admin passphrase to generate a pairing code.":
    "Geben Sie die Admin-Passphrase ein, um einen Kopplungscode zu erzeugen.",
  "Pair a New Device": "Neues Gerät koppeln",
  "That code expired. Generate a new one.":
    "Der Code ist abgelaufen. Erzeugen Sie einen neuen.",
  "Scan the code on the other device to pair it. The code is valid for 5 minutes.":
    "Scannen Sie den Code auf dem anderen Gerät, um es zu koppeln. Der Code gilt 5 Minuten.",
  "Admin passphrase": "Admin-Passphrase",
  "Generate Code": "Code erzeugen",
  "Expires in {seconds}s": "Läuft ab in {seconds} s",
  "Paired. This device is now a trusted member of that admin.":
    "Gekoppelt. Dieses Gerät gehört jetzt zu den vertrauenswürdigen Mitgliedern dieses Admins.",
  "Could not access the camera: {error}":
    "Zugriff auf die Kamera fehlgeschlagen: {error}",
  "Join by Scanning a QR Code": "Per QR-Code beitreten",
  "Point this device's camera at the pairing code shown on the admin device.":
    "Richten Sie die Kamera dieses Geräts auf den Kopplungscode am Admin-Gerät.",
  "Call this device": "Name für dieses Gerät",
  "Start Camera": "Kamera starten",
  "Looking for a code...": "Suche nach Code...",
  "Enter the origin device's address (ip:port). It isn't currently discovered on this network.":
    "Geben Sie die Adresse des Ursprungsgeräts ein (ip:port). Es ist derzeit nicht im Netzwerk sichtbar.",
  "Enter the admin passphrase to sign this approval.":
    "Geben Sie die Admin-Passphrase ein, um diese Freigabe zu signieren.",
  "New entry": "Neuer Eintrag",
  "Entry update": "Eintrag aktualisiert",
  "Entry deletion": "Eintrag gelöscht",
  "{tier} tier": "Stufe {tier}",
  "from {device}": "von {device}",
  "device {id}...": "Gerät {id}...",
  "Entry ID {id}... Content isn't visible here. Approving means you trust this device to make this change, not that you reviewed what it contains.":
    "Eintrags-ID {id}... Der Inhalt ist hier nicht sichtbar. Freigeben heißt, dass Sie diesem Gerät diese Änderung zutrauen, nicht dass Sie den Inhalt geprüft haben.",
  Approve: "Freigeben",
  Reject: "Ablehnen",
  "Origin device address (ip:port)":
    "Adresse des Ursprungsgeräts (ip:port)",
  "Signing...": "Wird signiert...",
  "Confirm approval": "Freigabe bestätigen",

  // Sync conflicts panel
  "These are approved edits from paired devices that couldn't be applied automatically because this device's copy had already changed since the edit was proposed. Pick which version to keep. The other one is discarded. A conflict in a tier that is not unlocked yet will not appear here. Unlock that tier and come back.":
    "Dies sind freigegebene Änderungen gekoppelter Geräte, die nicht automatisch übernommen wurden, weil sich die Kopie auf diesem Gerät seit dem Vorschlag geändert hat. Wählen Sie, welche Version bleibt. Die andere wird verworfen. Konflikte in einer noch nicht entsperrten Stufe erscheinen hier nicht. Entsperren Sie die Stufe und kommen Sie zurück.",
  "No unresolved conflicts right now.": "Derzeit keine offenen Konflikte.",
  'This entry no longer exists on this device. Only "Discard incoming" is available.':
    'Dieser Eintrag existiert auf diesem Gerät nicht mehr. Nur "Eingehende Version verwerfen" ist verfügbar.',
  "This device": "Dieses Gerät",
  Incoming: "Eingehend",
  "Hide password": "Passwort verbergen",
  "Show password": "Passwort anzeigen",
  "Keep this device's version": "Version dieses Geräts behalten",
  "Keep incoming version": "Eingehende Version behalten",
  "Discard incoming": "Eingehende Version verwerfen",
  // Pinning, custom fields, clipboard
  "Pin to top": "Oben anheften",
  Unpin: "Anheftung lösen",
  "Delete field": "Feld löschen",
  'Delete the "{label}" field?': "Feld „{label}“ löschen?",
  "Custom field: {label}": "Benutzerdefiniertes Feld: {label}",
  Pinned: "Angeheftet",
  "Custom fields": "Benutzerdefinierte Felder",
  Privacy: "Privatsphäre",
  "Clear clipboard after": "Zwischenablage leeren nach",
  "Copied secrets are removed from the clipboard after this many seconds.":
    "Kopierte Geheimnisse werden nach dieser Anzahl Sekunden aus der Zwischenablage entfernt.",
  "Clipboard clear delay in seconds": "Verzögerung zum Leeren der Zwischenablage in Sekunden",
  "Set 0 to never clear the clipboard automatically.":
    "Mit 0 wird die Zwischenablage nie automatisch geleert.",
  "Custom width": "Eigene Breite",
  "Custom height": "Eigene Höhe",
};
