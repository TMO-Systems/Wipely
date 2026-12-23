# Wipely

[![CI](https://github.com/TMO-Systems/Wipely/actions/workflows/ci.yml/badge.svg)](https://github.com/TMO-Systems/Wipely/actions/workflows/ci.yml)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue.svg)](LICENSE)
[![Security Policy](https://img.shields.io/badge/security-policy-green.svg)](SECURITY.md)

macOS-App, die für die Dauer einer Reinigung Tastatur, Trackpad und Display deines MacBooks sperrt — damit du dein Gerät putzen kannst, ohne ungewollte Eingaben oder Helligkeit. Schnellreinigung in 60 Sekunden, Rundum-Pflege in 3 Minuten, oder eigene Modi nach deinem Geschmack.

**Privacy-first:** keine Datenerfassung, kein Tracking, deaktivierbarer Update-Check (alle 24 h, opt-out in Einstellungen).

**Kostenlos und quelloffen:** alle Funktionen sind für alle frei, lizenziert unter der GPL-3.0.

**Status:** 1.0.6 (Build 6) ist als signierter Download live. Dieses Repository enthält den Stand für Build 7, in dem Premium und Lizenzschlüssel entfernt sind.

## Sicherheit & Compliance

| Dokument | Zweck |
|---|---|
| [`SECURITY.md`](SECURITY.md) | Vulnerability Disclosure Policy |
| [`LICENSE`](LICENSE) | GNU General Public License v3.0 |
| [`CHANGELOG.md`](CHANGELOG.md) | Versionierte Änderungen + Sicherheits-Patches |
| [`docs/PRIVACY.md`](docs/PRIVACY.md) | Technische Privacy-Architektur |
| [`docs/EMERGENCY-EXIT.md`](docs/EMERGENCY-EXIT.md) | Notfall-Exits während aktiver Sperre |

## Live-Hosting

- **Marketing & Download:** <https://wipely.tmo-systems.de/>
- **Sparkle-Appcast:** <https://wipely.tmo-systems.de/appcast.xml>

## Architektur in einem Atemzug

- **Plattform:** macOS 26+ (getestet auf 26 und 27), Apple Silicon, MacBook-only (Desktop-Macs werden beim Launch abgelehnt)
- **UI:** SwiftUI (mit ein paar AppKit-Inseln für Window-Management, NSAlert, Save-/Open-Panels)
- **Persistenz:** SwiftData (Sessions, Presets) + UserDefaults (Settings)
- **Input-Blocking:** `CGEventTap` auf Session-Level (ohne Privileged-Helper, App-Store-konform)
- **Power-Monitoring:** IOKit (`IOPSNotificationCreateRunLoopSource`) für Ladekabel-Zyklus-Unlock
- **Auto-Update:** [Sparkle 2](https://sparkle-project.org) mit EdDSA-signierten DMGs
- **Externe Dependencies:** nur Sparkle. Sonst nichts.

## Lokal entwickeln

```bash
git clone git@github.com:TMO-Systems/Wipely.git
cd Wipely
open Wipely/Wipely.xcodeproj
```

In Xcode: ⌘R startet die Debug-Konfiguration. Beim ersten Lauf:
1. macOS fragt nach Accessibility-Permission (für CGEventTap) — gewähren
2. Im Onboarding den Wizard durchlaufen
3. Reinigen, Settings entdecken, ⌘⇧S für die Statistiken

Im Debug-Build:
- Mini-5s-Reinigungs-Button im Hauptfenster

## Build-Configurations

| Config | Wofür | Bundle-ID | Sandbox |
|---|---|---|---|
| Debug | Entwicklung | `de.jeskekox.Wipely.dev` | aktiv |
| Release | Direct-Distribution (signiert + notarisiert) | `de.jeskekox.Wipely` | aus (Sparkle-Kompatibilität) |

App Store Configuration wurde 2026-04-27 entfernt — Wipely wird nach zweimaliger Rejection (Guideline 2.4.5, Accessibility-API für Nicht-Accessibility-Zwecke) ausschließlich direkt vertrieben.

## Release-Pipeline

```bash
# 1. Xcode → Product → Archive
# 2. Im Terminal:
bash scripts/release.sh 1.0 5 ~/Library/Developer/Xcode/Archives/<datum>/Wipely-<...>.xcarchive
```

Das Skript erledigt:
- App aus Archive exportieren (Developer-ID-signed)
- Sparkle-Keys via `plutil` in die Info.plist patchen
- Re-Signing mit Hardened Runtime
- DMG bauen
- An Apple Notary Service submitten (5–10 Min)
- Stapler aufs DMG
- EdDSA-Signatur für den Sparkle-Appcast erzeugen

Output: `build/Wipely-<version>-b<build>.dmg` + `build/appcast-entry.xml`. Den Item-Block manuell oben in `appcast/appcast.xml` einfügen, beide Files auf wipely.tmo-systems.de hochladen.

### Notarisierungs-Credentials

Liegen lokal in `~/.config/wipely/AuthKey_<KeyID>.p8` (mode 600). Wenn das Keychain-Profile mal verloren geht (passiert bei wiederholten `store-credentials`-Calls):

```bash
xcrun notarytool store-credentials "WIPELY_NOTARY" \
  --key ~/.config/wipely/AuthKey_<KeyID>.p8 \
  --key-id "<KeyID>" \
  --issuer "<Issuer-UUID aus App Store Connect>"
```

**KeyID** = Bestandteil des Dateinamens. **Issuer-UUID** = im App Store Connect → Users and Access → Integrations → App Store Connect API (account-weit, ändert sich nicht). Konkrete Werte gehören nicht ins Repo.

Die `.p8`-Datei ist das eigentliche Geheimnis und wird **nicht** committed (`.gitignore` filtert `*.p8`).

## Tests

```bash
xcodebuild test \
  -project Wipely/Wipely.xcodeproj \
  -scheme Wipely \
  -configuration Debug \
  -destination 'platform=macOS'
```

Aktuell ~130 Unit-Tests über die Suiten:
- `StatisticsAggregatorTests`, `StreakCalculatorTests`, `BadgeEvaluatorTests`, `StatisticsTimeRangeTests` — Engagement-Bundle
- `BackupRoundtripTests` — Backup-Export/Import
- `YearInReviewStatisticsTests`, `CleaningSessionTests`, `PowerSourceMonitorTests`, `OverlayModeTests`, `FullCleanViewModelTests`, …

UI-Tests sind aktuell deferred — die manuellen Test-Checklisten in `tests/manual/` decken die UX-kritischen Flows ab (CGEventTap, Permission-Flows, Sparkle-Update).

## Wichtige Architektur-Entscheidungen, die nicht offensichtlich sind

- **Kein Intern/Extern-Split bei Input-Blocking:** `cgSessionEventTap` führt alle HID-Events in einem Stream zusammen, Geräte-Herkunft ist ohne Privileged-Helper nicht zugänglich. Während der Reinigung sind alle Geräte gesperrt — auch externe.
- **Touch ID (M1.6) gestrichen:** Der Touch-ID-Dialog kommt während aktiver Reinigung nicht zuverlässig in den Fokus. Verbleibende Unlock-Pfade: Timer-Ablauf, Ladekabel-Zyklus, Power-Button-3 s.
- **PIN als Unlock (M2.4) gestrichen:** Architektonisch unmöglich, weil der Input-Blocker alle Tastatur-Events sperrt — ein PIN-Eingabefeld bekäme keine Zeichen.
- **Notifications/Reminders (M3.3) gestrichen:** Push-Notifications passen nicht zum Ritual-Charakter. „Du hast schon 7 Tage nicht geputzt" fühlt sich nach schlechtem Gewissen an, nicht nach Einladung.
- **iCloud-Sync UI versteckt (Stand 2026-04-28):** Code vollständig vorhanden, aber Entitlements + UI raus, weil SwiftData unter macOS 26 das CloudKit-Mirroring trotz `cloudKitDatabase: .none` auto-startet und beim Container-Setup crasht.

## Verzeichnisstruktur

```
Wipely/
├── Wipely.xcodeproj/                   ← Xcode-Projekt
└── Wipely/                             ← Source
    ├── WipelyApp.swift                 ← App-Entry, Scenes, ModelContainer
    ├── Core/                           ← Business-Logic ohne UI
    │   ├── Persistence/                ← SwiftData-Models, Backup, Seeder
    │   ├── InputBlocker/               ← CGEventTap
    │   ├── PowerSource/                ← IOKit-Watcher
    │   ├── Statistics/                 ← Aggregator + Streak (pure)
    │   ├── Badges/                     ← Badge-Enum + Evaluator
    │   ├── Settings/                   ← AppSettings, AppRelaunch
    │   ├── Updater/                    ← Sparkle-Wrapper
    │   ├── Appearance/                 ← AppearanceMode + Theme
    │   ├── Display/                    ← Gamma-Dimmer
    │   └── ...
    ├── Features/                       ← UI pro Feature
    │   ├── MainWindow/
    │   ├── Cleaning/                   ← QuickClean, FullClean, Infinite + Overlays
    │   ├── Settings/
    │   ├── Onboarding/                 ← 6-Step-Wizard + PermissionGate
    │   ├── Statistics/                 ← Window, Heatmap, Badges, Streak
    │   ├── PresetEditor/
    │   ├── YearInReview/
    │   ├── About/
    │   └── Help/
    ├── Design/                         ← Tokens, Logo, Components, Haptics
    ├── Localization/                   ← .xcstrings (de/en/fr/es/it, 100 % Coverage)
    ├── Wipely.entitlements             ← Debug (sandbox)
    └── Wipely-Release.entitlements     ← Release (no sandbox, Sparkle-kompatibel)

WipelyTests/                            ← Unit-Tests
WipelyUITests/                          ← UI-Tests (deferred)

scripts/release.sh                     ← Build/Sign/Notarize-Pipeline
appcast/appcast.xml                    ← Sparkle-Feed (wird hochgeladen)
legal/wipely-site/                     ← Statische HTML-Seiten der Subdomain
tests/manual/                          ← Manuelle Test-Checklisten pro Phase
```

## Lizenz

Copyright © 2025–2026 TMO Systems / Timo Kox

Wipely ist freie Software: Du darfst sie unter den Bedingungen der GNU General Public License, Version 3 oder (nach deiner Wahl) jeder späteren Version, weitergeben und verändern. Sie wird ohne jede Garantie bereitgestellt. Der vollständige Text steht in [`LICENSE`](LICENSE).

[Sparkle](https://github.com/sparkle-project/Sparkle) steht unter eigener, MIT-artiger Lizenz.

## Sicherheit melden

Bitte **nicht** via öffentliches Issue. Coordinated Disclosure an
**security@tmo-systems.de** — Details in [`SECURITY.md`](SECURITY.md).
