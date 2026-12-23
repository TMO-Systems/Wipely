//
//  BackupArchive.swift
//  Wipely › Core › Persistence
//
//  Versioniertes Codable-Container-Format für ein vollständiges Wipely-
//  Backup. Wird von `BackupExporter` geschrieben und von `BackupImporter`
//  gelesen. Pure Datentyp — keine SwiftData-Abhängigkeit, keine UI.
//
//  WAS WIRD GESICHERT
//    - alle abgeschlossenen + abgebrochenen `CleaningSession`-Einträge
//    - alle `UserPreset` inkl. ihrer `UserPhaseStep`-Phasen
//    - der Großteil von `AppSettings` (sichere, nicht-sensible Werte)
//    - Streak-Stand: verfügbare Freezes, gefrostete Tage, längste Streak
//    - Badge-Stand: alle freigeschalteten Badges + Erst-Erreichungs-Datum
//    - Auto-Freeze-Nachvollziehbarkeit: letzter Batch + Zeitstempel
//
//  WAS NICHT GESICHERT WIRD (bewusst)
//    - `hasCompletedOnboarding` — auf einem frischen Gerät bewusst neu
//      durchlaufen lassen (Permission-Flow, Sprache).
//    - `appearanceMode` / `theme` — UI-Präferenz, nicht datentypisch.
//
//  VERSIONIERUNG
//  `wipelyBackupVersion: Int` ist der einzige Schlüssel ohne Default —
//  ein Backup ohne Version wird vom Importer abgelehnt. Schema-Bumps
//  in der Zukunft (z.B. neue `CleaningSession`-Felder) erhöhen die
//  Version und der Importer mappt rückwärts.
//

import Foundation


nonisolated struct BackupArchive: Codable, Sendable {

    /// Aktuelle Schema-Version. Bei Breaking-Changes hochzählen + Importer
    /// um Migrations-Pfad erweitern.
    ///
    /// **v2 (2026-05-13):** Integritäts-Checksum `dataChecksum` hinzugefügt.
    /// v1-Backups (ohne Checksum) werden weiterhin akzeptiert (Importer
    /// loggt nur eine Notice), damit ältere Backups nicht plötzlich
    /// unbrauchbar werden.
    static let currentVersion: Int = 2

    /// Schema-Version dieser konkreten Backup-Instanz.
    var wipelyBackupVersion: Int

    /// Wann wurde das Backup geschrieben (ISO-8601, automatisch beim Export).
    var exportedAt: Date

    /// App-Version (MARKETING_VERSION) zum Export-Zeitpunkt — rein
    /// dokumentarisch im JSON sichtbar, nicht für Migrations-Logik.
    var appVersion: String

    /// SHA256-Hex über die JSON-Serialisierung des Archives mit
    /// `dataChecksum = nil` (deterministische `sortedKeys`-Variante).
    /// Beim Import wird der gespeicherte Wert ausgelesen, das Field auf
    /// nil gesetzt, neu kodiert und der Hash verglichen.
    ///
    /// **Threat-Modell:** Schützt gegen versehentliche Datei-Korruption
    /// (Bit-Flips beim Transfer) und naive manuelle Manipulation. KEIN
    /// HMAC mit Geheimnis — wer den App-Source hat, kann auch beliebige
    /// Checksums neu berechnen. Für eine Single-User-App ist das die
    /// richtige Stufe: User vertraut eigenen Backups, das Field schützt
    /// vor Unfällen, nicht vor Angreifern mit App-Code-Zugriff.
    ///
    /// Optional, weil v1-Backups das Field nicht haben.
    var dataChecksum: String?

    var sessions: [Entry.Session]
    var presets: [Entry.Preset]
    var settings: Entry.Settings
    var streak: Entry.Streak
    var badges: [Entry.Badge]


    enum Entry {

        struct Session: Codable, Sendable {
            var id: UUID
            var startedAt: Date
            var duration: TimeInterval
            var preset: String
            var completed: Bool
        }

        struct Preset: Codable, Sendable {
            var id: UUID
            var name: String
            var subtitle: String
            var iconName: String
            var isBuiltIn: Bool
            var sortOrder: Int
            var builtInKey: String?
            var phases: [Phase]

            struct Phase: Codable, Sendable {
                var id: UUID
                var kindRaw: String
                var duration: TimeInterval
                var order: Int
            }
        }

        struct Settings: Codable, Sendable {
            var chargerCycleEnabled: Bool
            var autostartEnabled: Bool
            var lastYearInReviewShownFor: Int
            var preferredLanguage: String
            var menuBarExtraEnabled: Bool
            var iCloudSyncEnabled: Bool
        }

        struct Streak: Codable, Sendable {
            var freezesAvailable: Int
            var frozenDays: [Date]
            var longestEver: Int
            var lastAutoFreezeBatch: [Date]
            var lastAutoFreezeAppliedAt: Date?
        }

        struct Badge: Codable, Sendable {
            var rawValue: String   // Badge.rawValue (z.B. "firstClean")
            var unlockedAt: Date
        }
    }
}
