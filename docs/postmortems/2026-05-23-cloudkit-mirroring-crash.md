# Postmortem — CloudKit-Mirroring-Crash beim App-Start (1.0(3))

**Datum:** 2026-05-23 | **Severity:** S1 (Production-Crash, einzelner User, App nicht startbar) |
**Status:** Hotfix in 1.0.4 unterwegs

## Was passiert ist

Ein User meldete einen Crash beim Start von Wipely 1.0(3) auf einem
MacBookPro18,2 (M1 Pro, 14"/16"-Modell) mit macOS 26.3.1. Vollständiger
Crash-Report siehe Anhang. Kurz:

```
Process: Wipely 1.0 (3)
Triggered by Thread 2 — Dispatch queue: com.apple.coredata.cloudkit.queue
Exception: EXC_BREAKPOINT (SIGTRAP), brk 1

Thread 2 Stack:
  CloudKit (intern, unbenannt 4 Frames)
  -[PFCloudKitContainerProvider containerWithIdentifier:options:]
  -[PFCloudKitSetupAssistant _initializeCloudKitForObservedStore:...]
  __52-[NSCloudKitMirroringDelegate _performSetupRequest:]_block_invoke
  __92-[NSCloudKitMirroringDelegate _openTransactionWithLabel:...]_block_invoke
```

CoreData versucht beim Store-Open CloudKit-Mirroring zu initialisieren
und scheitert mit einem Apple-internen `brk 1` (uncatchable os_crash),
weil keine CloudKit-Container-Identität verfügbar ist (Entitlements
wurden in 1.0(3) explizit entfernt).

## Auswirkung

- **Reichweite:** unbekannt, bisher 1 bestätigter User. Wahrscheinlich
  alle User, die schon mal eine Wipely-Version mit iCloud-Entitlement
  (vor 1.0(3)) ausgeführt haben + jetzt auf macOS 26.3+ sind.
- **App-Verhalten:** Crash beim Launch, vor jedem User-Code.
- **Recovery-Pfad für User:** App neu installieren UND
  `~/Library/Application Support/de.jeskekox.Wipely/` manuell löschen.
  Kein User würde das von selbst herausfinden.

## Wie wir es entdeckt haben

User schickte den Crash-Report direkt an den Maintainer. Kein Crash-Reporter im
Einsatz (bewusste Entscheidung gegen
Telemetrie). **Ohne** den User-Report hätten wir den Bug nicht
gefunden, bis weitere User crashen würden.

→ **Lesson 1:** Die Privacy-vs-Operability-Abwägung darf
nochmal vor v1.1 hinterfragt werden. Ein **opt-in** Crash-Reporter
(z.B. eigener Endpoint mit minimalen Daten, kein Sentry/Crashlytics)
wäre ein Kompromiss.

## Warum wir's übersehen haben

Beim Build 1.0(3)-Release haben wir den iCloud-Sync-Code + Entitlements
entfernt und davon ausgegangen, dass das reicht. Folgendes übersehen:

1. **Migration-Pfad nicht berücksichtigt.** Wir haben den Code für
   _frische_ Installationen geprüft, aber nicht den Pfad „User hat
   schon mal CloudKit-Build laufen lassen". Auf dessen Maschine liegt
   ein SQLite-Store mit CloudKit-Metadata, und CoreData erkennt das
   beim Öffnen — auch ohne Entitlement.

2. **`cloudKitDatabase: .none` Default nicht zuverlässig.** Wir hatten
   den Param weggelassen, weil ein älterer Kommentar (von April 2026)
   sagte, dass Default = `.none` ist. Auf macOS 26.3.1 verhält sich
   das anders.

3. **Kein Test für legacy-Store-Recovery.** Unsere `BackupRoundtripTests`
   und `SchemaMigrationTests` decken nur die SwiftData-eigene
   Schema-Migration ab, nicht die Apple-CloudKit-Metadata-Migration.

4. **Test-Mac hat nie CloudKit-Entitlement gehabt.** Der Entwicklungs-Mac wurde
   von Anfang an mit der no-CloudKit-Config gebaut. Damit konnten wir
   den Bug bei keiner unserer manuellen Test-Runs reproduzieren.

## Was wir tun (Hotfix 1.0.4)

### 1. Code-Fix: 3-Schicht-Verteidigung

**`WipelyApp.swift`:**
- Vor `ModelContainer.init`: `CloudKitMetadataCleaner.sanitizeIfNeeded()`
  prüft das Filesystem auf `ckAssetFiles/`-Verzeichnisse und
  CloudKit-Sidecar-Files. Wenn gefunden: alles in
  `Application Support/Wipely/quarantine/<timestamp>-<name>` verschieben.
  → SwiftData öffnet daraufhin einen frischen Store, kein CloudKit-
  Setup.
- `ModelConfiguration(... cloudKitDatabase: .none)` — explizit.
- Sowohl persistenter als auch In-Memory-Fallback gleichermaßen
  konfiguriert.

**`CloudKitMetadataCleaner.swift` (neu):**
- Idempotent über UserDefaults-Marker `cloudkit.cleanup.completed.v1`.
- Best-effort: failure beim Verschieben → löschen statt App-Crash.
- Quarantäne statt Löschung, damit User notfalls den Store wieder
  manuell mounten kann.

### 2. Daten-Verlust für betroffene User

Bei Cleanup-Trigger gehen die SwiftData-Daten verloren (Sessions,
Custom-Modi). Trade-off:
- **Pro:** App startet wieder.
- **Contra:** User verliert lokal seine Reinigungs-Historie.
- **Mitigation:** Quarantäne-Verzeichnis bleibt bestehen; technisch
  könnte ein erfahrener User die SQLite-Datei wieder einsetzen,
  nachdem CoreData den frischen Store angelegt hat.

User-Communication wird das transparent machen.

### 3. Regression-Tests

`CloudKitMetadataCleanerTests.swift` — 4 neue Tests:
- Cleaner ist sicher auf leerem Filesystem
- Idempotenz über Marker
- Fingierte ckAssetFiles werden + Store werden in Quarantäne verschoben
- Marker-Reset funktioniert für Test-Setup

## Zeitleiste

| Zeit (UTC+2)   | Ereignis |
|---|---|
| 2026-05-23 08:33:35 | User-Crash auf MacBookPro18,2, macOS 26.3.1 |
| 2026-05-23 08:35   | Crash-Report an den Maintainer per Mail |
| 2026-05-23 08:38   | Diagnose: NSCloudKitMirroringDelegate auf Thread 2 |
| 2026-05-23 08:40   | Hotfix-Code in `WipelyApp.swift` + `CloudKitMetadataCleaner.swift` |
| 2026-05-23 08:44   | 4 Regression-Tests grün, alle 203 bestehenden Tests grün |
| 2026-05-23 ~09:00  | _Hotfix-Commit, Build 4, Notarisierung, Appcast-Update_ |
| 2026-05-23 ~10:00  | _User-Antwort + 1.0.4 ausgeliefert_ |

## Was wir richtig gemacht haben

- **Defensiv-Programmierung im Persistence-Layer:** Der
  In-Memory-Fallback im `ModelContainer`-Init hätte (für andere
  Crash-Klassen) gegriffen. Hier nicht relevant, weil der Crash auf
  einem anderen Thread und in Apple-Code passierte, aber das Pattern
  bleibt richtig.
- **Privacy-by-Design** ist nach wie vor die korrekte
  Default-Wahl — auch wenn dieser Vorfall einen Argumentations-
  Aufhänger für Re-Evaluation liefert.

## Was wir besser machen können

1. **Migrations-Tests:** Bei jedem Capability-Removal (CloudKit,
   HealthKit, etc.) muss ein Test existieren, der den Pfad
   „User hat alten Build gehabt → neuer Build" durchspielt.
2. **macOS-Version-Matrix:** Wir testen auf macOS 26.x — aber „26.x"
   ist nicht ein Punkt, sondern eine Reihe von Patch-Releases mit
   teils nicht-trivialen Verhaltensänderungen. Eine Test-Matrix mit
   wenigstens 2–3 Punkten ist empfohlen.
3. **Crash-Visibility:** Ohne User-Report hätten wir das nicht
   bemerkt. Opt-in Crash-Reporting wird ernsthaft geprüft.
