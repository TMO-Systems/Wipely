//
//  BackupRoundtripTests.swift
//  WipelyTests
//
//  Sicherstellt, dass `BackupExporter.encode(...)` + `BackupImporter.decode(...)`
//  ein lossless-Roundtrip garantieren — und dass `apply(...)` die
//  bestehenden Daten korrekt durch das Backup ersetzt.
//

import Testing
import Foundation
import SwiftData
@testable import Wipely


@Suite("Backup — Export/Import Roundtrip")
@MainActor
struct BackupRoundtripTests {

    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(
            for: CleaningSession.self, UserPreset.self, UserPhaseStep.self,
            configurations: config
        )
    }


    @Test("Encode + Decode liefert identisches Archive")
    func encodeDecodeRoundtrip() throws {
        let original = BackupArchive(
            wipelyBackupVersion: 1,
            exportedAt: Date(timeIntervalSince1970: 1_700_000_000),
            appVersion: "1.0",
            sessions: [
                .init(
                    id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
                    startedAt: Date(timeIntervalSince1970: 1_690_000_000),
                    duration: 60,
                    preset: "quickClean",
                    completed: true
                )
            ],
            presets: [
                .init(
                    id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
                    name: "Mein Modus",
                    subtitle: "Custom",
                    iconName: "drop.fill",
                    isBuiltIn: false,
                    sortOrder: 5,
                    builtInKey: nil,
                    phases: [
                        .init(
                            id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
                            kindRaw: "tastatur",
                            duration: 90,
                            order: 0
                        )
                    ]
                )
            ],
            settings: .init(
                chargerCycleEnabled: false,
                autostartEnabled: true,
                lastYearInReviewShownFor: 2025,
                preferredLanguage: "english",
                menuBarExtraEnabled: true,
                iCloudSyncEnabled: true
            ),
            streak: .init(
                freezesAvailable: 2,
                frozenDays: [Date(timeIntervalSince1970: 1_695_000_000)],
                longestEver: 14,
                lastAutoFreezeBatch: [],
                lastAutoFreezeAppliedAt: nil
            ),
            badges: [
                .init(rawValue: "firstClean", unlockedAt: Date(timeIntervalSince1970: 1_690_000_000)),
                .init(rawValue: "weekStreak", unlockedAt: Date(timeIntervalSince1970: 1_695_000_000)),
            ]
        )

        let data = try BackupExporter.encode(original)
        let decoded = try BackupImporter.decode(data)

        #expect(decoded.wipelyBackupVersion == original.wipelyBackupVersion)
        #expect(decoded.appVersion == original.appVersion)
        #expect(decoded.sessions.count == 1)
        #expect(decoded.sessions[0].preset == "quickClean")
        #expect(decoded.presets.count == 1)
        #expect(decoded.presets[0].phases.count == 1)
        #expect(decoded.settings.preferredLanguage == "english")
        #expect(decoded.streak.freezesAvailable == 2)
        #expect(decoded.streak.longestEver == 14)
        #expect(decoded.badges.count == 2)
    }


    @Test("Decode lehnt zukünftige Schema-Version ab")
    func rejectsFutureVersion() throws {
        let future = BackupArchive(
            wipelyBackupVersion: 999,
            exportedAt: Date(),
            appVersion: "999.0",
            sessions: [],
            presets: [],
            settings: .init(
                chargerCycleEnabled: true,
                autostartEnabled: false,
                lastYearInReviewShownFor: 0,
                preferredLanguage: "system",
                menuBarExtraEnabled: false,
                iCloudSyncEnabled: false
            ),
            streak: .init(
                freezesAvailable: 0,
                frozenDays: [],
                longestEver: 0,
                lastAutoFreezeBatch: [],
                lastAutoFreezeAppliedAt: nil
            ),
            badges: []
        )

        let data = try BackupExporter.encode(future)

        #expect(throws: BackupImporter.ImportError.self) {
            try BackupImporter.decode(data)
        }
    }


    @Test("Apply ersetzt bestehende Sessions + Presets durch Backup-Inhalt")
    func applyReplacesData() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let settings = AppSettings()

        // Bestehende Daten anlegen
        let oldSession = CleaningSession(
            startedAt: Date(timeIntervalSince1970: 1_600_000_000),
            duration: 30,
            preset: "alt",
            completed: true
        )
        context.insert(oldSession)
        let oldPreset = UserPreset(name: "Alt", subtitle: "alt", isBuiltIn: false)
        context.insert(oldPreset)
        try context.save()

        // Vor-Import-Sanity
        #expect(try context.fetch(FetchDescriptor<CleaningSession>()).count == 1)

        // Archive bauen + apply
        let archive = BackupArchive(
            wipelyBackupVersion: 1,
            exportedAt: Date(),
            appVersion: "1.0",
            sessions: [
                .init(
                    id: UUID(),
                    startedAt: Date(timeIntervalSince1970: 1_700_000_000),
                    duration: 90,
                    preset: "neu",
                    completed: true
                )
            ],
            presets: [],   // keine User-Presets im Backup
            settings: .init(
                chargerCycleEnabled: false,
                autostartEnabled: true,
                lastYearInReviewShownFor: 2025,
                preferredLanguage: "english",
                menuBarExtraEnabled: true,
                iCloudSyncEnabled: false
            ),
            streak: .init(
                freezesAvailable: 1,
                frozenDays: [],
                longestEver: 7,
                lastAutoFreezeBatch: [],
                lastAutoFreezeAppliedAt: nil
            ),
            badges: [
                .init(rawValue: "firstClean", unlockedAt: Date(timeIntervalSince1970: 1_690_000_000))
            ]
        )

        try BackupImporter.apply(archive: archive, context: context, settings: settings)

        // Nur die neue Session ist da
        let postSessions = try context.fetch(FetchDescriptor<CleaningSession>())
        #expect(postSessions.count == 1)
        #expect(postSessions.first?.preset == "neu")

        // Settings übernommen
        #expect(settings.chargerCycleEnabled == false)
        #expect(settings.autostartEnabled == true)
        #expect(settings.streakFreezesAvailable == 1)
        #expect(settings.longestStreakEver == 7)

        // Badges übernommen
        #expect(settings.unlockedBadges["firstClean"] != nil)
    }


    @Test("Apply ignoriert unbekannte Badge-Cases")
    func applySkipsUnknownBadges() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let settings = AppSettings()

        let archive = BackupArchive(
            wipelyBackupVersion: 1,
            exportedAt: Date(),
            appVersion: "1.0",
            sessions: [],
            presets: [],
            settings: .init(
                chargerCycleEnabled: true,
                autostartEnabled: false,
                lastYearInReviewShownFor: 0,
                preferredLanguage: "system",
                menuBarExtraEnabled: false,
                iCloudSyncEnabled: false
            ),
            streak: .init(
                freezesAvailable: 0,
                frozenDays: [],
                longestEver: 0,
                lastAutoFreezeBatch: [],
                lastAutoFreezeAppliedAt: nil
            ),
            badges: [
                .init(rawValue: "firstClean", unlockedAt: Date()),
                .init(rawValue: "futureBadgeFromV2", unlockedAt: Date()),
            ]
        )

        try BackupImporter.apply(archive: archive, context: context, settings: settings)

        #expect(settings.unlockedBadges.count == 1)
        #expect(settings.unlockedBadges["firstClean"] != nil)
        #expect(settings.unlockedBadges["futureBadgeFromV2"] == nil)
    }


    // MARK: - N1: Checksum-Integrität

    @Test("v2-Backup hat eingebettete dataChecksum nach Encode")
    func v2BackupGetsChecksum() throws {
        let archive = BackupArchive(
            wipelyBackupVersion: 2,
            exportedAt: Date(timeIntervalSince1970: 1_700_000_000),
            appVersion: "1.0",
            sessions: [],
            presets: [],
            settings: .init(
                chargerCycleEnabled: true,
                autostartEnabled: false,
                lastYearInReviewShownFor: 0,
                preferredLanguage: "system",
                menuBarExtraEnabled: false,
                iCloudSyncEnabled: false
            ),
            streak: .init(
                freezesAvailable: 0,
                frozenDays: [],
                longestEver: 0,
                lastAutoFreezeBatch: [],
                lastAutoFreezeAppliedAt: nil
            ),
            badges: []
        )

        let data = try BackupExporter.encode(archive)
        let decoded = try BackupImporter.decode(data)

        // Checksum-Field ist gesetzt und Hex-Format (64 Zeichen für SHA256)
        #expect(decoded.dataChecksum != nil)
        #expect(decoded.dataChecksum?.count == 64)
        #expect(decoded.dataChecksum?.allSatisfy { $0.isHexDigit } == true)
    }


    @Test("Manipuliertes v2-Backup wird mit checksumMismatch abgelehnt")
    func tamperedV2BackupIsRejected() throws {
        let archive = BackupArchive(
            wipelyBackupVersion: 2,
            exportedAt: Date(timeIntervalSince1970: 1_700_000_000),
            appVersion: "1.0",
            sessions: [
                .init(id: UUID(), startedAt: Date(), duration: 60, preset: "quickClean", completed: true)
            ],
            presets: [],
            settings: .init(
                chargerCycleEnabled: true, autostartEnabled: false,
                lastYearInReviewShownFor: 0, preferredLanguage: "system",
                menuBarExtraEnabled: false, iCloudSyncEnabled: false
            ),
            streak: .init(freezesAvailable: 0, frozenDays: [], longestEver: 0,
                          lastAutoFreezeBatch: [], lastAutoFreezeAppliedAt: nil),
            badges: []
        )

        let data = try BackupExporter.encode(archive)
        // Manipulation: einen Buchstaben im JSON ändern (preset-Name)
        var json = String(data: data, encoding: .utf8)!
        json = json.replacingOccurrences(of: "\"quickClean\"", with: "\"manipulated\"")
        let tampered = Data(json.utf8)

        #expect(throws: BackupImporter.ImportError.self) {
            try BackupImporter.decode(tampered)
        }
    }


    @Test("v1-Backup ohne Checksum geht trotzdem durch (backward-compat)")
    func v1BackupNoChecksumStillAccepted() throws {
        let archive = BackupArchive(
            wipelyBackupVersion: 1,   // alte Version, kein Checksum-Field
            exportedAt: Date(timeIntervalSince1970: 1_690_000_000),
            appVersion: "0.9",
            sessions: [],
            presets: [],
            settings: .init(
                chargerCycleEnabled: true, autostartEnabled: false,
                lastYearInReviewShownFor: 0, preferredLanguage: "system",
                menuBarExtraEnabled: false, iCloudSyncEnabled: false
            ),
            streak: .init(freezesAvailable: 0, frozenDays: [], longestEver: 0,
                          lastAutoFreezeBatch: [], lastAutoFreezeAppliedAt: nil),
            badges: []
        )

        let data = try BackupExporter.encode(archive)
        // Decode darf nicht werfen, auch wenn der Encoder einen
        // Checksum geschrieben hat — der wird nur für v2+ geprüft.
        let decoded = try BackupImporter.decode(data)
        #expect(decoded.wipelyBackupVersion == 1)
    }
}
