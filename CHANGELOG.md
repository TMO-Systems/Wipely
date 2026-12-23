# Changelog

Alle bemerkenswerten Änderungen an Wipely werden hier dokumentiert.
Format orientiert sich lose an [Keep a Changelog](https://keepachangelog.com/de/1.1.0/);
Versionsschema folgt [SemVer](https://semver.org/lang/de/).

## [1.0.8] — unveröffentlicht

### Behoben
- Einrichtung: „Zurück“ und „Weiter“ werden bei kleinem Fenster nicht mehr abgeschnitten.
- Einrichtung nennt nur noch das Ladekabel als Weg, die Reinigung vorzeitig zu beenden. Einstellungen und Unendlichkeits-Modus weisen darauf hin, dass der Ein-/Ausschalter den Mac ausschaltet.

## [1.0.7] — 2026-12-23

### Verändert

- **Alle Funktionen sind kostenlos.** Premium, Paywall und Lizenzschlüssel
  sind entfernt: beliebig viele eigene Modi, alle Themes, die volle
  Statistik und der Log-Export stehen allen offen.
- Alte Lizenz-Einträge im Schlüsselbund werden beim Start entfernt.
- **Wipely ist freie Software** unter der GPL-3.0.
- Die App wird nur noch für Apple Silicon gebaut.

### Sicherheit

- **Sparkle 2.10.1 → 2.11.0** (Auto-Updater). Enthält u. a. den Fix für
  einen möglichen Sandbox-Escape (GHSA-rw5q-p75w-q253), Signatur-Prüfung
  für Feeds und Schutz vor Links, die nicht vom User geklickt wurden.

## [1.0.6] — 2026-11-25

### Verändert

- Release-DMG heißt jetzt `Wipely-<version>-b<build>.dmg`.

## [1.0.5] — 2026-11-25

### Verändert

- **macOS-27-Kompatibilität geprüft.** Build, Release-Build und alle 207
  Unit-Tests laufen unter macOS 27.2.1 mit Xcode 27.2 (SDK 27.2) ohne
  Warnungen. Deployment-Target bleibt macOS 26.0.
- **Swift-6-Concurrency-Warnungen beseitigt** (`BackupArchive`,
  `BackupExporter`, `BackupImporter`, `WipelyLogger`, Updater-Callback).
  Kein Verhaltensunterschied.
- **Sparkle 2.9.1 → 2.10.1** (Auto-Updater).

## [1.0.4] — 2026-05-23

### Sicherheit / Bugfix

- **Hotfix: Crash beim App-Start auf macOS 26.3.1.** Wer Wipely 1.0(2)
  oder älter mit aktivem iCloud-Sync installiert hatte und dann auf
  Build (3) aktualisiert hat, konnte die App auf macOS 26.3.1 nicht
  mehr starten — Apple's `NSCloudKitMirroringDelegate` versuchte sich
  trotz fehlender Entitlements zu initialisieren und crashte. Wipely
  räumt jetzt beim ersten Start legacy CloudKit-Spuren in ein
  Quarantäne-Verzeichnis und stellt explizit `cloudKitDatabase: .none`
  ein. Betroffene User verlieren leider ihre lokale Reinigungs-Historie
  (Quarantäne unter `~/Library/Application Support/Wipely/quarantine/`,
  technisch wiederherstellbar). Postmortem:
  `docs/postmortems/2026-05-23-cloudkit-mirroring-crash.md`.

### Hinzugefügt

- Regression-Tests für den CloudKit-Cleanup-Pfad (4 neue Tests in
  `CloudKitMetadataCleanerTests`).

## [1.0.3] — 2026-05-13

### Hinzugefügt
- Statistik-Fenster (⌘⇧S) mit Heatmap, Streak-Counter und Modus-Verteilung
- 12 Badges mit Live-Toast bei Unlock
- Streak mit Freeze-Mechanik — automatisches Retten verpasster Tage (rückgängig machbar)
- 3 zusätzliche Themes (Forest, Sunset, Lavender), alle WCAG-2.2-AAA
- Theme-Auswahl im Onboarding
- Vollständiges JSON-Backup (Export + Import) mit SHA256-Integritätsprüfung
- Backup-Import-Undo mit 7-Tage-Fenster
- Zeitraum-Filter im Statistik-Fenster (30 / 90 / 365 / All)

### Verändert
- Theme-Farbe propagiert konsistent durch die ganze App
- Lokalisierung 100 % in 5 Sprachen (DE, EN, FR, ES, IT)
- Sicherheits-Härtung: Backup-Integrität

### Behoben
- Doppeltes Haptik-Feedback bei Klicks mit Force-Touch-Trackpad

### Sicherheit
- N1: SHA256-Checksum embedded in Backup-Archive v2
- N2: Pre-Import-Snapshot mit 7-Tage-Undo-Fenster
- N3: Snapshot-Datei chmod 0600 (Owner-only-readable)
- N4: Pfad-/Hash-Logging mit `privacy: .private`
- N5: Backup-Import-Pfad konsolidiert auf eine Quelle der Wahrheit

## [1.0.2] — 2026-04-24

### Hinzugefügt
- Schnellreinigung (60 s) + Rundum-Pflege (3 min)
- Eigene Reinigungs-Modi frei konfigurierbar
- Fünf Sprachen, WCAG 2.2 AAA

### Sicherheit
- Privacy-first: keine Datenerfassung, keine Netzwerkzugriffe außer Update-Check

## [1.0.1] — interne Builds, nicht veröffentlicht

## [1.0.0] — interne Builds, nicht veröffentlicht
