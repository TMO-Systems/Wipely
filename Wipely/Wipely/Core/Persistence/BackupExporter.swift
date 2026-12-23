//
//  BackupExporter.swift
//  Wipely › Core › Persistence
//
//  Sammelt Sessions, Presets, Settings, Streak und Badges in ein
//  `BackupArchive` und serialisiert es als pretty-printed JSON. Pure
//  Funktion bis auf den `JSONEncoder`-Aufruf — keine UI, kein File-IO.
//

import Foundation
import CryptoKit


nonisolated enum BackupExporter {

    // MARK: - Vorschlags-Dateiname

    nonisolated static func suggestedFilename(today: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        return "wipely-backup-\(formatter.string(from: today)).json"
    }


    // MARK: - Snapshot bauen

    /// Sammelt den vollständigen aktuellen Stand als `BackupArchive`.
    /// Trennung von Snapshot und Encode, damit Tests das Snapshot-
    /// Mapping ohne JSON-Roundtrip prüfen können.
    @MainActor
    static func snapshot(
        sessions: [CleaningSession],
        presets: [UserPreset],
        settings: AppSettings,
        appVersion: String
    ) -> BackupArchive {
        let mappedSessions = sessions.map {
            BackupArchive.Entry.Session(
                id: $0.id,
                startedAt: $0.startedAt,
                duration: $0.duration,
                preset: $0.preset,
                completed: $0.completed
            )
        }

        let mappedPresets = presets.map { preset in
            BackupArchive.Entry.Preset(
                id: preset.id,
                name: preset.name,
                subtitle: preset.subtitle,
                iconName: preset.iconName,
                isBuiltIn: preset.isBuiltIn,
                sortOrder: preset.sortOrder,
                builtInKey: preset.builtInKey,
                phases: (preset.phases ?? []).map {
                    BackupArchive.Entry.Preset.Phase(
                        id: $0.id,
                        kindRaw: $0.kindRaw,
                        duration: $0.duration,
                        order: $0.order
                    )
                }
            )
        }

        let mappedSettings = BackupArchive.Entry.Settings(
            chargerCycleEnabled: settings.chargerCycleEnabled,
            autostartEnabled: settings.autostartEnabled,
            lastYearInReviewShownFor: settings.lastYearInReviewShownFor,
            preferredLanguage: settings.preferredLanguage.rawValue,
            menuBarExtraEnabled: settings.menuBarExtraEnabled,
            iCloudSyncEnabled: settings.iCloudSyncEnabled
        )

        let mappedStreak = BackupArchive.Entry.Streak(
            freezesAvailable: settings.streakFreezesAvailable,
            frozenDays: settings.streakFrozenDays,
            longestEver: settings.longestStreakEver,
            lastAutoFreezeBatch: settings.lastAutoFreezeBatch,
            lastAutoFreezeAppliedAt: settings.lastAutoFreezeAppliedAt
        )

        let mappedBadges = settings.unlockedBadges.map {
            BackupArchive.Entry.Badge(rawValue: $0.key, unlockedAt: $0.value)
        }
        .sorted { $0.rawValue < $1.rawValue }   // deterministic für Diff-Stabilität

        return BackupArchive(
            wipelyBackupVersion: BackupArchive.currentVersion,
            exportedAt: Date(),
            appVersion: appVersion,
            dataChecksum: nil,   // wird beim `encode()` befüllt
            sessions: mappedSessions,
            presets: mappedPresets,
            settings: mappedSettings,
            streak: mappedStreak,
            badges: mappedBadges
        )
    }


    // MARK: - Encode

    /// Serialisiert ein Archive zu JSON (pretty-printed, ISO-8601-Daten).
    /// Berechnet vorher die SHA256-Checksum über das Archive **mit
    /// `dataChecksum = nil`** und schreibt das Hex-Ergebnis ins Archive,
    /// bevor encodiert wird. Beim Import muss derselbe Trick angewendet
    /// werden (siehe `BackupImporter.verifyChecksum`).
    /// Wirft `EncodingError`, falls einer der Werte nicht serialisierbar
    /// ist (höchst unwahrscheinlich bei reinen Datentypen).
    nonisolated static func encode(_ archive: BackupArchive) throws -> Data {
        // Schritt 1: Archive mit nil-Checksum zur deterministischen JSON-
        // Form encodieren — das ist die kanonische Form, über die wir
        // signieren.
        var archiveForChecksum = archive
        archiveForChecksum.dataChecksum = nil
        let canonicalBytes = try canonicalEncode(archiveForChecksum)

        // Schritt 2: SHA256-Hex berechnen.
        let digest = SHA256.hash(data: canonicalBytes)
        let hex = digest.map { String(format: "%02x", $0) }.joined()

        // Schritt 3: Archive mit echter Checksum nochmal serialisieren —
        // jetzt mit `.prettyPrinted` für menschen-lesbares Output.
        var finalArchive = archive
        finalArchive.dataChecksum = hex
        let prettyEncoder = JSONEncoder()
        prettyEncoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        prettyEncoder.dateEncodingStrategy = .iso8601
        return try prettyEncoder.encode(finalArchive)
    }

    /// Kanonische, kompakte JSON-Form für die Checksum-Berechnung.
    /// `sortedKeys` + `withoutEscapingSlashes` machen das Output stabil
    /// unabhängig von Insertion-Order, `iso8601` macht Daten unabhängig
    /// von Locale/Timezone. Nicht pretty-printed — wir wollen die Bytes
    /// für den Hash, nicht für Augen.
    nonisolated private static func canonicalEncode(_ archive: BackupArchive) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(archive)
    }


    /// Convenience-Wrapper: snapshot + encode in einem Schritt.
    @MainActor
    static func export(
        sessions: [CleaningSession],
        presets: [UserPreset],
        settings: AppSettings,
        appVersion: String
    ) throws -> Data {
        let archive = snapshot(
            sessions: sessions,
            presets: presets,
            settings: settings,
            appVersion: appVersion
        )
        return try encode(archive)
    }
}
