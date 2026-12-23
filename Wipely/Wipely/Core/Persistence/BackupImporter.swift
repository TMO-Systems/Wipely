//
//  BackupImporter.swift
//  Wipely › Core › Persistence
//
//  Liest ein `BackupArchive`-JSON und schreibt es zurück in SwiftData
//  + `AppSettings`. **Replace-Strategie:** vorhandene Sessions, Presets,
//  Streak- und Badge-Daten werden gelöscht und durch das Backup ersetzt.
//  Begründung: Merge wäre intransparent (welcher Datensatz „gewinnt" bei
//  Konflikten?) — der User-Erwartung „Backup wiederherstellen" entspricht
//  ein vollständiges Reset auf den Backup-Stand. Die Settings-UI zeigt
//  einen Confirm-Dialog vor dem Import.
//
//  WAS NICHT ÜBERSCHRIEBEN WIRD
//    - Onboarding-Flag — wir wollen keine Backup-Datei verwenden, um auf
//      einem frischen Gerät das Onboarding zu überspringen
//    - Theme- und Appearance-Mode — Settings-UI-Präferenzen
//

import Foundation
import CryptoKit
import SwiftData
import os


nonisolated enum BackupImporter {

    enum ImportError: LocalizedError, Sendable {
        case unsupportedVersion(Int)
        case decodeFailed(String)
        case tooLarge(Int)
        case checksumMismatch

        var errorDescription: String? {
            switch self {
            case .unsupportedVersion(let v):
                return String(localized: "Backup-Version \(v) ist nicht kompatibel mit dieser Wipely-Version.")
            case .decodeFailed(let detail):
                return String(localized: "Backup-Datei konnte nicht gelesen werden: \(detail)")
            case .tooLarge(let bytes):
                let mb = bytes / (1024 * 1024)
                return String(localized: "Backup-Datei ist zu groß (\(mb) MB). Erlaubt sind maximal 50 MB.")
            case .checksumMismatch:
                return String(localized: "Backup-Datei wurde verändert oder ist beschädigt. Die eingebettete Prüfsumme stimmt nicht mit dem Inhalt überein.")
            }
        }
    }


    // MARK: - Limits

    /// Größtes akzeptiertes Backup. 50 MB entspricht selbst bei sehr
    /// langen Power-Usern (10.000+ Sessions, viele Custom-Presets) noch
    /// dem Mehrfachen einer realistischen Datei. Schützt gegen DoS
    /// durch pathologisch große JSON-Eingaben.
    private static let maxBackupBytes: Int = 50 * 1024 * 1024

    /// Maximale String-Länge pro Feld (Name, Subtitle, Icon-Name etc.).
    /// 1000 Zeichen ist großzügig — UI-Felder sind auf deutlich weniger
    /// begrenzt; alles darüber kommt aus einer manipulierten Datei.
    private static let maxStringLength: Int = 1000

    /// Maximale Anzahl Items in einer Liste — schützt gegen
    /// „one-million-presets"-Angriffe ohne die echten Power-User zu
    /// behindern.
    private static let maxListCount: Int = 100_000

    /// Trimmt String defensiv auf `maxStringLength`. Statt zu werfen
    /// kappen wir — das macht den Import robust ggü. unsauberen oder
    /// migrationsbedingt zu langen Werten, ohne Daten ganz zu verlieren.
    private static func clampString(_ s: String) -> String {
        guard s.count > maxStringLength else { return s }
        return String(s.prefix(maxStringLength))
    }


    // MARK: - Decode

    /// Parst einen rohen JSON-`Data`-Stream zu einem `BackupArchive`.
    /// Wirft `.tooLarge` bei Eingaben über `maxBackupBytes`,
    /// `.decodeFailed` bei JSON-Fehlern, `.unsupportedVersion` falls
    /// die Schema-Version neuer ist als wir verstehen.
    nonisolated static func decode(_ data: Data) throws -> BackupArchive {
        // Size-Gate: lieber früh ablehnen als Memory verbraten.
        guard data.count <= maxBackupBytes else {
            throw ImportError.tooLarge(data.count)
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let archive: BackupArchive
        do {
            archive = try decoder.decode(BackupArchive.self, from: data)
        } catch {
            throw ImportError.decodeFailed(error.localizedDescription)
        }

        guard archive.wipelyBackupVersion <= BackupArchive.currentVersion else {
            throw ImportError.unsupportedVersion(archive.wipelyBackupVersion)
        }

        // List-Count-Gate: nach erfolgreichem Decode prüfen, ob die
        // Listen halbwegs realistisch sind. Schützt vor 10-MB-JSON-
        // Datei mit 1.000.000 winzigen Einträgen, die zwar unter
        // maxBackupBytes bleibt aber den ModelContext fluten würde.
        guard archive.sessions.count <= maxListCount,
              archive.presets.count <= maxListCount,
              archive.badges.count <= maxListCount,
              archive.streak.frozenDays.count <= maxListCount else {
            throw ImportError.decodeFailed("Backup enthält unrealistisch viele Einträge")
        }

        // Integritäts-Checksum prüfen — fail-closed bei v2+. v1-Backups
        // (vor dem Checksum-Feature) gehen ohne Verifikation durch, damit
        // ältere Exports nicht plötzlich unbrauchbar werden.
        if archive.wipelyBackupVersion >= 2 {
            try verifyChecksum(archive)
        } else {
            WipelyLogger.persistence.notice(
                "Backup ohne dataChecksum (v\(archive.wipelyBackupVersion, privacy: .public)) — keine Integritätsprüfung möglich"
            )
        }

        return archive
    }


    /// Berechnet die kanonische SHA256-Hex über das Archive mit
    /// `dataChecksum = nil` und vergleicht mit dem im Archive gespeicherten
    /// Wert. Wirft `.checksumMismatch` bei Differenz oder fehlendem Feld.
    nonisolated private static func verifyChecksum(_ archive: BackupArchive) throws {
        guard let embedded = archive.dataChecksum, !embedded.isEmpty else {
            // v2+ MUSS eine Checksum haben — Fehlen ist Tampering-Indikator.
            throw ImportError.checksumMismatch
        }

        // Re-encoden mit nil-Checksum, kanonisch wie beim Export.
        var stripped = archive
        stripped.dataChecksum = nil

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601

        let canonicalBytes: Data
        do {
            canonicalBytes = try encoder.encode(stripped)
        } catch {
            throw ImportError.decodeFailed("Re-Encoding für Checksum-Prüfung fehlgeschlagen")
        }

        let digest = SHA256.hash(data: canonicalBytes)
        let computed = digest.map { String(format: "%02x", $0) }.joined()

        // Constant-time-Vergleich der Hex-Strings.
        guard sha256HexEquals(embedded.lowercased(), computed.lowercased()) else {
            // N4-Härtung: Embedded-Hash ist .private — bei einem
            // manipulierten Backup würde sonst der Angreifer-Hash im
            // System-Log landen. Computed bleibt public (rein
            // deterministisch aus Code, kein Info-Leak).
            WipelyLogger.persistence.error(
                "Backup-Checksum-Mismatch: erwartet=\(computed, privacy: .public), gespeichert=\(embedded, privacy: .private)"
            )
            throw ImportError.checksumMismatch
        }
    }

    /// Constant-time-Vergleich zweier gleichlanger Hex-Strings.
    /// Eigenes Vergleichs-Loop, weil `String ==` early-exit macht und
    /// dadurch theoretisch Timing-Info leakt. Bei lokaler Backup-
    /// Prüfung kein realer Angriffsvektor, aber zero-cost-Hardening.
    nonisolated private static func sha256HexEquals(_ a: String, _ b: String) -> Bool {
        let aBytes = Array(a.utf8)
        let bBytes = Array(b.utf8)
        guard aBytes.count == bBytes.count else { return false }
        var diff: UInt8 = 0
        for i in 0..<aBytes.count {
            diff |= aBytes[i] ^ bBytes[i]
        }
        return diff == 0
    }


    // MARK: - Apply

    /// Wendet ein Archive auf den ModelContainer + AppSettings an. **Destruktiv:**
    /// löscht zuerst alle bestehenden Sessions + alle nicht-Built-In-Presets,
    /// überschreibt dann Streak-/Badge-Daten in `AppSettings`. Built-In-Presets
    /// werden via `PresetSeeder` nach dem Import wieder ersichtlich gemacht
    /// (idempotent — wenn das Backup sie schon enthält, wird der Seeder no-op).
    ///
    /// **Pre-Import-Snapshot:** Bevor irgendetwas gelöscht wird, exportieren
    /// wir den aktuellen Zustand als JSON-Datei nach
    /// `~/Library/Application Support/Wipely/snapshots/` und merken uns den
    /// Pfad in `AppSettings.lastBackupSnapshotPath`. Innerhalb von 7 Tagen
    /// kann der User den Import via `undoLastImport(...)` rückgängig machen.
    @MainActor
    static func apply(
        archive: BackupArchive,
        context: ModelContext,
        settings: AppSettings,
        appVersion: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0",
        createSnapshot: Bool = true
    ) throws {
        WipelyLogger.persistence.info(
            "Backup-Import startet: \(archive.sessions.count, privacy: .public) Sessions, \(archive.presets.count, privacy: .public) Presets"
        )

        // 0. Pre-Import-Snapshot des aktuellen Stands speichern, damit
        // der User den Import per Undo-Button rückgängig machen kann.
        // Wenn das Schreiben fehlschlägt (z.B. Disk voll), loggen wir
        // einen Fehler und fahren trotzdem fort — Backup-Import zu
        // blockieren wäre der schlechtere Default.
        //
        // N5-Härtung: Ein einziger Code-Pfad für regulären Import UND
        // Undo. `createSnapshot=false` beim Undo verhindert die Snapshot-
        // Loop (sonst würde der Undo selbst zum neuen "letzten Import").
        if createSnapshot {
            do {
                try snapshotCurrentState(
                    context: context,
                    settings: settings,
                    appVersion: appVersion
                )
            } catch {
                WipelyLogger.persistence.error(
                    "Pre-Import-Snapshot fehlgeschlagen: \(String(describing: error), privacy: .public) — fahre trotzdem fort"
                )
            }
        }

        // 1. Bestehende Sessions löschen
        let existingSessions = try context.fetch(FetchDescriptor<CleaningSession>())
        for session in existingSessions {
            context.delete(session)
        }

        // 2. Bestehende Presets löschen (cascade entfernt die Phasen mit)
        let existingPresets = try context.fetch(FetchDescriptor<UserPreset>())
        for preset in existingPresets {
            context.delete(preset)
        }

        // 3. Sessions aus Backup einfügen (preset-String clampen — könnte
        // bei manipulierter Datei beliebig lang sein)
        for entry in archive.sessions {
            let session = CleaningSession(
                id: entry.id,
                startedAt: entry.startedAt,
                duration: entry.duration,
                preset: Self.clampString(entry.preset),
                completed: entry.completed
            )
            context.insert(session)
        }

        // 4. Presets aus Backup einfügen (mit Phasen). Alle User-Strings
        // werden auf maxStringLength gekappt; unbekannte Phase-Kinds
        // führen jetzt zu einem Throw statt zum stillen .tastatur-
        // Fallback — Datenintegrität geht vor Fallback-Toleranz.
        for entry in archive.presets {
            let preset = UserPreset(
                id: entry.id,
                name: Self.clampString(entry.name),
                subtitle: Self.clampString(entry.subtitle),
                iconName: Self.clampString(entry.iconName),
                isBuiltIn: entry.isBuiltIn,
                sortOrder: entry.sortOrder,
                builtInKey: entry.builtInKey.map(Self.clampString)
            )
            context.insert(preset)

            for phaseEntry in entry.phases {
                guard let kind = Phase(rawStringValue: phaseEntry.kindRaw) else {
                    throw ImportError.decodeFailed(
                        "Unbekannter Phase-Kind \(phaseEntry.kindRaw) — Backup vermutlich aus neuerer Wipely-Version"
                    )
                }
                let phase = UserPhaseStep(
                    id: phaseEntry.id,
                    kind: kind,
                    duration: phaseEntry.duration,
                    order: phaseEntry.order
                )
                context.insert(phase)
                phase.preset = preset
            }
        }

        try context.save()

        // 5. Falls Backup keine Built-Ins enthält: nachsäen.
        // Idempotent — wenn das Backup sie hat, übergeht der Seeder.
        PresetSeeder.seedIfNeeded(context: context)

        // 6. Settings überschreiben
        settings.chargerCycleEnabled = archive.settings.chargerCycleEnabled
        settings.autostartEnabled = archive.settings.autostartEnabled
        settings.lastYearInReviewShownFor = archive.settings.lastYearInReviewShownFor
        if let lang = PreferredLanguage(rawValue: archive.settings.preferredLanguage) {
            settings.preferredLanguage = lang
        }
        settings.menuBarExtraEnabled = archive.settings.menuBarExtraEnabled
        settings.iCloudSyncEnabled = archive.settings.iCloudSyncEnabled

        // 7. Streak-Stand übernehmen
        settings.streakFreezesAvailable = archive.streak.freezesAvailable
        settings.streakFrozenDays = archive.streak.frozenDays
        settings.longestStreakEver = archive.streak.longestEver
        settings.lastAutoFreezeBatch = archive.streak.lastAutoFreezeBatch
        settings.lastAutoFreezeAppliedAt = archive.streak.lastAutoFreezeAppliedAt

        // 8. Badges übernehmen — nur Cases, die diese App-Version kennt
        var badgeMap: [String: Date] = [:]
        for entry in archive.badges {
            // Validieren: bekannter Badge-Case? Unbekannte überspringen wir.
            if Badge(rawValue: entry.rawValue) != nil {
                badgeMap[entry.rawValue] = entry.unlockedAt
            }
        }
        settings.unlockedBadges = badgeMap

        WipelyLogger.persistence.info(
            "Backup-Import abgeschlossen: \(archive.sessions.count, privacy: .public) Sessions, \(archive.presets.count, privacy: .public) Presets, \(badgeMap.count, privacy: .public) Badges"
        )
    }


    /// Convenience-Wrapper: decode + apply in einem Schritt.
    @MainActor
    static func importBackup(
        from data: Data,
        context: ModelContext,
        settings: AppSettings
    ) throws {
        let archive = try decode(data)
        try apply(archive: archive, context: context, settings: settings)
    }


    // MARK: - Pre-Import-Snapshot (Undo-Support)

    /// Zeitfenster, in dem ein Pre-Import-Snapshot per Undo-Button
    /// zurückgespielt werden kann. Analog zum Auto-Freeze-Undo-Fenster:
    /// ältere Imports gelten als implizit akzeptiert.
    static let undoWindow: TimeInterval = 7 * 24 * 3600

    /// Pfad zum Snapshot-Verzeichnis. Bewusst in Application Support
    /// (nicht in `~/Library/Caches`), damit Snapshots eine Mac-Restart-
    /// und macOS-Cleanup-überlebende Persistenz haben.
    @MainActor
    private static func snapshotsDirectory() throws -> URL {
        let fileManager = FileManager.default
        let appSupport = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let dir = appSupport
            .appendingPathComponent("Wipely", isDirectory: true)
            .appendingPathComponent("snapshots", isDirectory: true)
        try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Sammelt den aktuellen Stand (Sessions + Presets + Settings +
    /// Streak + Badges) als BackupArchive und schreibt ihn ins
    /// Snapshot-Verzeichnis. Alte Snapshots vom selben Tag werden
    /// überschrieben — wir wollen genau einen „letzten" Snapshot.
    @MainActor
    private static func snapshotCurrentState(
        context: ModelContext,
        settings: AppSettings,
        appVersion: String
    ) throws {
        // Aktuelle Sessions + Presets sammeln
        let sessions = try context.fetch(FetchDescriptor<CleaningSession>())
        let presets = try context.fetch(FetchDescriptor<UserPreset>())

        // Archive bauen via BackupExporter (gleiche Logik wie regulärer
        // Export → Snapshot ist ein vollwertiges Backup).
        let archive = BackupExporter.snapshot(
            sessions: sessions,
            presets: presets,
            settings: settings,
            appVersion: appVersion
        )
        let data = try BackupExporter.encode(archive)

        // Datei schreiben — Timestamp im Namen für Nachvollziehbarkeit
        // im Filesystem, auch wenn UI nur den letzten anzeigt.
        let timestamp = ISO8601DateFormatter().string(from: Date())
            .replacingOccurrences(of: ":", with: "-")
        let url = try snapshotsDirectory()
            .appendingPathComponent("pre-import-\(timestamp).json")
        try data.write(to: url, options: .atomic)

        // N3-Härtung: Datei nur für den Owner lesbar machen (rw-------).
        // Default wären 644 — bei deaktivierter Sandbox könnte ein anderer
        // Prozess unter demselben User-Account die JSON lesen. Snapshot
        // enthält Session-History + Badge-Stand, ergo "kein PII, aber
        // auch nicht für andere bestimmt".
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o600],
            ofItemAtPath: url.path
        )

        // Alten Snapshot (falls noch da) aufräumen, damit das Verzeichnis
        // nicht wächst. Wir halten genau einen Undo-Slot.
        cleanupOldSnapshots(keeping: url, settings: settings)

        settings.lastBackupSnapshotPath = url.path
        settings.lastBackupSnapshotAt = Date()

        WipelyLogger.persistence.info(
            "Pre-Import-Snapshot geschrieben: \(url.path, privacy: .private) (\(data.count, privacy: .public) Bytes)"
        )
    }

    /// Löscht alle Snapshot-Dateien außer der aktuellen.
    @MainActor
    private static func cleanupOldSnapshots(keeping currentURL: URL, settings: AppSettings) {
        guard let dir = try? snapshotsDirectory() else { return }
        let contents = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        for url in contents where url != currentURL {
            try? FileManager.default.removeItem(at: url)
        }
    }


    // MARK: - Undo

    /// Macht den letzten Backup-Import rückgängig: liest den Pre-Import-
    /// Snapshot, wendet ihn an, und räumt den Snapshot weg. Wirft, wenn
    /// kein gültiger Snapshot vorhanden oder zu alt ist.
    @MainActor
    static func undoLastImport(
        context: ModelContext,
        settings: AppSettings
    ) throws {
        guard let pathString = settings.lastBackupSnapshotPath,
              let snapshotAt = settings.lastBackupSnapshotAt else {
            throw ImportError.decodeFailed("Kein Undo-Snapshot verfügbar")
        }

        // Zeitfenster prüfen — Defense gegen versehentliches Undo nach
        // langer Zeit.
        guard Date().timeIntervalSince(snapshotAt) < undoWindow else {
            // Outdated → räumen wir gleich auf
            try? FileManager.default.removeItem(atPath: pathString)
            settings.lastBackupSnapshotPath = nil
            settings.lastBackupSnapshotAt = nil
            throw ImportError.decodeFailed("Snapshot zu alt für Undo")
        }

        let url = URL(fileURLWithPath: pathString)
        let data = try Data(contentsOf: url)
        // Re-use kompletten Import-Pfad inkl. Checksum-Verifikation —
        // ein eigener Snapshot ist auch nur ein Backup.
        let archive = try decode(data)

        // Apply darf jetzt KEINEN neuen Snapshot anlegen, sonst würde
        // der gerade durchgeführte Undo unwiederrufbar (statt zum
        // letzten echten Import wäre der Snapshot dann der Undo selbst).
        try apply(archive: archive, context: context, settings: settings, createSnapshot: false)

        // Snapshot-Datei + Tracking aufräumen
        try? FileManager.default.removeItem(at: url)
        settings.lastBackupSnapshotPath = nil
        settings.lastBackupSnapshotAt = nil

        WipelyLogger.persistence.info("Backup-Undo erfolgreich: \(archive.sessions.count, privacy: .public) Sessions wiederhergestellt")
    }

}
