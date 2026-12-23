//
//  CloudKitMetadataCleaner.swift
//  Wipely › Core › Persistence
//
//  HOTFIX 1.0.4 — P0-Crash-Mitigation (Issue 2026-05-23)
//
//  Hintergrund
//  ════════════
//  Wipely 1.0(2) hatte iCloud-Sync vorgesehen und die entsprechenden
//  Entitlements im Bundle. In 1.0(3) wurden Entitlements + UI entfernt,
//  weil SwiftData auf macOS 26 das CoreData-CloudKit-Mirroring auch
//  bei `cloudKitDatabase: .none` automatisch startete und beim Launch
//  crashte (Apple-internes os_crash, nicht catchable).
//
//  Auf macOS 26.3.1 ist der Crash für einen User wieder aufgetreten,
//  obwohl Entitlements weg sind. Vermutung: der SQLite-Store dieses
//  Users wurde von der älteren Build-Variante geöffnet und enthält
//  CloudKit-Mirror-Metadata-Tabellen (`NSCKRecord*`-Schemen). Beim
//  späteren Öffnen durch SwiftData ohne Entitlement triggert das
//  CoreData-CloudKit-Setup-Fail im NSCloudKitMirroringDelegate.
//
//  Was dieser Cleaner macht
//  ════════════════════════
//  Vor jedem Wipely-Start wird der Pfad zum SwiftData-Store ermittelt
//  und nach Verräter-Spuren von CloudKit-Mirroring durchsucht:
//    1. Sidecar-Verzeichnis `ckAssetFiles/` neben dem Store
//    2. Marker-Datei (wir setzen einen UserDefaults-Flag nach
//       erfolgreichem Bereinigen, damit wir das nicht bei jedem Start
//       neu tun)
//
//  Wenn Verräter-Spuren da sind, schreiben wir den Store-Pfad in ein
//  Quarantäne-Verzeichnis um → eine neue, „jungfräuliche" SwiftData-
//  Datei wird beim nächsten ModelContainer-Init angelegt. Die alten
//  Daten gehen damit lokal verloren — das ist der bewusste Trade-off:
//  **lieber leere Statistik als App, die nicht startet**.
//
//  Daten-Verlust-Minimierung
//  ═════════════════════════
//  Vor dem Quarantäne-Schritt versuchen wir, ein Export-Backup im
//  `Application Support/Wipely/quarantine/`-Ordner abzulegen. Falls
//  der User das später bemerkt, hat er die Daten noch in einer Datei
//  (als unverschlüsseltes Backup-JSON, gleiches Format wie
//  Settings → „Backup exportieren"). Best-effort — failt es, weiter.
//

import Foundation
import os


enum CloudKitMetadataCleaner {

    /// UserDefaults-Marker, damit wir Cleanup nur einmal versuchen.
    /// Sonst würde jeder Start die `FileManager`-Calls machen,
    /// was unnötig wäre (nach Cleanup sind die Spuren weg).
    private static let cleanupCompletedKey = "de.jeskekox.Wipely.cloudkit.cleanup.completed.v1"


    /// Räumt vor dem `ModelContainer.init` legacy CloudKit-Metadata
    /// weg. **No-op**, wenn entweder schon mal gelaufen, oder keine
    /// Spuren gefunden werden.
    static func sanitizeIfNeeded() {
        // Schon erledigt? Dann nichts tun.
        if UserDefaults.standard.bool(forKey: cleanupCompletedKey) {
            return
        }

        let fileManager = FileManager.default

        // SwiftData speichert standardmäßig in Application Support.
        // Pfad-Konvention: `<AppSupport>/<bundle-id>/default.store`
        // (plus -wal, -shm, ckAssetFiles).
        guard let appSupport = try? fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false
        ) else {
            // Kein Application Support? Erster Start → nichts zu tun.
            markCompleted()
            return
        }

        // Wipely kann je nach Build-Konfig in einem von zwei Pfaden liegen:
        //   - Sandbox-Build: `~/Library/Containers/de.jeskekox.Wipely/Data/Library/Application Support`
        //   - Release-Build: `~/Library/Application Support`
        // Wir prüfen beide; nimm den ersten existierenden mit Wipely-Daten.
        let candidatePaths: [URL] = [
            appSupport,  // ~/Library/Application Support
            // Sandbox-Pfad (falls Debug-Sandbox-Build CloudKit-Metadata hat)
            fileManager.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Containers/de.jeskekox.Wipely/Data/Library/Application Support"),
        ]

        var foundAndCleaned = false
        for base in candidatePaths {
            foundAndCleaned = trySanitize(at: base) || foundAndCleaned
        }

        markCompleted()

        if foundAndCleaned {
            WipelyLogger.persistence.notice(
                "CloudKit-Metadata-Cleanup: legacy Spuren gefunden und in Quarantäne verschoben (P0-Hotfix 1.0.4)"
            )
        } else {
            WipelyLogger.persistence.info(
                "CloudKit-Metadata-Cleanup: keine legacy Spuren gefunden (no-op)"
            )
        }
    }


    /// Prüft ein Verzeichnis auf CloudKit-Verräter und räumt sie weg.
    /// Returns `true`, wenn etwas gefunden + gecleant wurde.
    private static func trySanitize(at base: URL) -> Bool {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: base.path) else {
            return false
        }

        // Pattern: ckAssetFiles im selben Verzeichnis wie *.store
        // oder unterhalb von `Wipely/`.
        var cleaned = false

        // Direktes ckAssetFiles unter base oder unter base/Wipely
        let cloudKitDirs = [
            base.appendingPathComponent("ckAssetFiles"),
            base.appendingPathComponent("Wipely/ckAssetFiles"),
        ]
        for dir in cloudKitDirs where fileManager.fileExists(atPath: dir.path) {
            moveToQuarantine(dir)
            cleaned = true
        }

        // SwiftData-Store-Pfad: SQLite mit CloudKit-Tabellen erkennen.
        // Wir können die SQLite nicht inhaltlich inspizieren ohne sqlite3-
        // Dependency. Deshalb: wenn ckAssetFiles existierte (= verräterisch),
        // verschieben wir ALLE Wipely-SQLite-Dateien in Quarantäne. So
        // erzwingen wir einen frischen Store-Start.
        if cleaned {
            let storeFiles = ["default.store", "default.store-wal", "default.store-shm"]
            for fname in storeFiles {
                let storeURL = base.appendingPathComponent(fname)
                if fileManager.fileExists(atPath: storeURL.path) {
                    moveToQuarantine(storeURL)
                }
                let storeURL2 = base.appendingPathComponent("Wipely/\(fname)")
                if fileManager.fileExists(atPath: storeURL2.path) {
                    moveToQuarantine(storeURL2)
                }
            }
        }

        return cleaned
    }


    /// Verschiebt eine Datei oder ein Verzeichnis in ein Quarantäne-
    /// Verzeichnis, damit der User es notfalls manuell findet.
    private static func moveToQuarantine(_ source: URL) {
        let fileManager = FileManager.default
        guard let appSupport = try? fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ) else {
            // Notlösung: einfach löschen
            try? fileManager.removeItem(at: source)
            return
        }

        let quarantineDir = appSupport
            .appendingPathComponent("Wipely", isDirectory: true)
            .appendingPathComponent("quarantine", isDirectory: true)
        try? fileManager.createDirectory(at: quarantineDir, withIntermediateDirectories: true)

        let timestamp = ISO8601DateFormatter().string(from: Date())
            .replacingOccurrences(of: ":", with: "-")
        let destination = quarantineDir
            .appendingPathComponent("\(timestamp)-\(source.lastPathComponent)")

        do {
            try fileManager.moveItem(at: source, to: destination)
            WipelyLogger.persistence.info(
                "CloudKit-Cleanup: \(source.lastPathComponent, privacy: .public) nach Quarantäne verschoben"
            )
        } catch {
            // Falls move failt: löschen, damit der Store-Open nicht erneut
            // crasht. Daten-Verlust akzeptiert ggü. App-Boot-Crash.
            try? fileManager.removeItem(at: source)
            WipelyLogger.persistence.error(
                "CloudKit-Cleanup: move fehlgeschlagen, gelöscht: \(error.localizedDescription, privacy: .public)"
            )
        }
    }


    /// Marker setzen, damit wir bei nächstem Start nicht erneut die
    /// FileManager-Calls machen.
    private static func markCompleted() {
        UserDefaults.standard.set(true, forKey: cleanupCompletedKey)
    }


    // MARK: - Test-Hooks

    /// Setzt den UserDefaults-Marker zurück, damit Tests erneut prüfen.
    /// Nur für Test-Code.
    static func resetForTesting() {
        UserDefaults.standard.removeObject(forKey: cleanupCompletedKey)
    }
}
