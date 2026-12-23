# Privacy — Wipely

**Stand:** 2026-12-23 | **Verbindlich:** [https://wipely.tmo-systems.de/datenschutz](https://wipely.tmo-systems.de/datenschutz)

Diese Repo-Datei fasst die Privacy-Architektur von Wipely technisch
zusammen. Die rechtsverbindliche Datenschutzerklärung steht auf der
offiziellen Webseite.

## Datenverarbeitung — Übersicht

Wipely ist eine **lokale macOS-App ohne Backend**. Es gibt keine
Nutzer-Konten, **keine Cloud-Synchronisation** (in 1.0.x ist
iCloud-Sync architektonisch vorgesehen, aber **deaktiviert** —
Entitlement ist leer, UI-Toggle ist disabled), keine Analytics,
keine Telemetrie.

### Was die App lokal speichert

| Daten | Ort | Verschlüsselung |
|---|---|---|
| Reinigungs-Sessions (Timestamp + Dauer + Preset) | SwiftData-Store unter `~/Library/Containers/de.jeskekox.Wipely/Data/Library/Application Support` bzw. `~/Library/Application Support/Wipely/` | FileVault-only |
| Eigene Reinigungs-Modi | dito | dito |
| Streak-Stand, Badge-Stand, UI-Präferenzen | UserDefaults (`~/Library/Preferences/de.jeskekox.Wipely.plist`) | FileVault-only |
| Backup-Snapshots (Pre-Import-Undo) | `~/Library/Application Support/Wipely/snapshots/`, chmod 0600, max. 1 Slot, max. 7 Tage alt | FileVault-only |

**Es werden keine personenbezogenen Daten erfasst.**

### Was die App ans Netz schickt

| Zweck | Empfänger | Daten | Häufigkeit |
|---|---|---|---|
| Update-Check (Sparkle) | `wipely.tmo-systems.de` | HTTP-Standard-Header (User-Agent, IP via TCP) | alle 24 h, deaktivierbar in Einstellungen |
| Update-Download (Sparkle) | `wipely.tmo-systems.de` | dito | nur wenn User akzeptiert |

**Kein Tracking. Kein Profiling. Keine Werbe-IDs. Keine
Crash-Reports an Dritte.**

## DSGVO — Betroffenenrechte

| Recht | Umsetzung |
|---|---|
| Auskunft (Art. 15) | Einstellungen → "Daten exportieren" liefert JSON-Backup |
| Berichtigung (Art. 16) | Settings + Manuelles Editieren des JSON-Backups |
| Löschung (Art. 17) | Einstellungen → "Alles zurücksetzen…" — entfernt Reinigungs-Log, eigene Modi und Einstellungen (mit Bestätigungsdialog) |
| Datenübertragbarkeit (Art. 20) | JSON-Backup ist offen dokumentiert (`docs/BACKUP-FORMAT.md` _todo_) |
| Widerspruch (Art. 21) | Update-Check in Einstellungen deaktivierbar |

## Rechtsgrundlage der Verarbeitung

- **Lokale Speicherung:** Art. 6 (1) lit. b DSGVO — Vertragserfüllung
  (App-Funktion ohne Datenbestand nicht möglich)
- **Update-Check:** Art. 6 (1) lit. f DSGVO — berechtigtes Interesse
  (Sicherheits-Updates); Opt-Out vorhanden

## Auftragsverarbeiter

- **Apple Inc.** (Notarization-Submission beim Build, Sparkle-Update-
  Downloads via Apple-Servern als Edge) — kein laufender Datenfluss zu
  Apple während Wipely läuft.

Keine weiteren Sub-Processors.

## Kontakt

datenschutz@tmo-systems.de
