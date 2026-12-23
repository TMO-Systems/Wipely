//
//  AppResetterTests.swift
//  WipelyTests
//
//  Tests für AppResetter: räumt UserDefaults + SwiftData korrekt ab und
//  säht die Built-In-Presets wieder neu.
//

import Testing
import Foundation
import SwiftData
@testable import Wipely


/// `.serialized`: Tests schreiben in `UserDefaults.standard` und nutzen
/// NotificationCenter global — parallele Läufe würden sich gegenseitig
/// im State stören und falsche Reds produzieren.
@Suite("AppResetter — Hard-Reset", .serialized)
@MainActor
struct AppResetterTests {

    /// Frischer In-Memory-Container + Context, damit jeder Test isoliert läuft.
    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(
            for: CleaningSession.self, UserPreset.self, UserPhaseStep.self,
            configurations: config
        )
    }

    /// Isoliertes UserDefaults-Suite, damit die App-Defaults des Entwicklers
    /// nicht angefasst werden.
    private func makeDefaults(suiteName: String = "AppResetterTests-\(UUID())") -> UserDefaults {
        let defaults = UserDefaults(suiteName: suiteName)!
        for key in AppResetter.userDefaultsKeys {
            defaults.removeObject(forKey: key)
        }
        return defaults
    }

    @Test("Reset löscht UserDefaults und setzt AppSettings auf Defaults")
    func resetsDefaults() throws {
        let defaults = makeDefaults()

        // Wir können die echte AppSettings nicht auf ein Custom-Defaults
        // umlenken (intern `.standard`), also prüfen wir den Effekt auf
        // der Instanz: nach Reset müssen alle Observable-Werte wieder
        // auf Default stehen. Die Standard-UserDefaults-Seite testen wir
        // separat nicht — das ist Implementierungs-Detail.
        let settings = AppSettings()
        settings.chargerCycleEnabled = false
        settings.autostartEnabled = true
        settings.hasCompletedOnboarding = true
        settings.lastYearInReviewShownFor = 2025

        let container = try makeContainer()
        AppResetter.resetAll(context: container.mainContext, settings: settings, defaults: defaults)

        #expect(settings.chargerCycleEnabled == true)
        #expect(settings.autostartEnabled == false)
        #expect(settings.hasCompletedOnboarding == false)
        #expect(settings.lastYearInReviewShownFor == 0)

        // Aufräumen der globalen UserDefaults, die von der AppSettings-Instanz
        // ungewollt berührt wurden.
        for key in AppResetter.userDefaultsKeys {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    @Test("Reset löscht Sessions und säht Built-Ins neu")
    func resetsSwiftData() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let defaults = makeDefaults()
        let settings = AppSettings()

        // Ausgangsstand: 2 Sessions, 1 User-Preset (plus kein Built-In noch)
        context.insert(CleaningSession(startedAt: Date(), duration: 60, preset: "quickClean", completed: true))
        context.insert(CleaningSession(startedAt: Date(), duration: 90, preset: "infinite",   completed: true))
        let userPreset = UserPreset(
            name: "Mein Modus",
            subtitle: "Test",
            iconName: "drop.fill",
            isBuiltIn: false,
            sortOrder: 10
        )
        context.insert(userPreset)
        let phase = UserPhaseStep(kind: .tastatur, duration: 30, order: 0)
        context.insert(phase)
        phase.preset = userPreset
        try context.save()

        let sessionsBefore = try context.fetch(FetchDescriptor<CleaningSession>())
        #expect(sessionsBefore.count == 2)

        AppResetter.resetAll(context: context, settings: settings, defaults: defaults)

        let sessionsAfter = try context.fetch(FetchDescriptor<CleaningSession>())
        #expect(sessionsAfter.isEmpty, "Sessions sollten alle gelöscht sein")

        let presetsAfter = try context.fetch(FetchDescriptor<UserPreset>())
        let builtIns = presetsAfter.filter { $0.isBuiltIn }
        let userPresets = presetsAfter.filter { !$0.isBuiltIn }

        #expect(userPresets.isEmpty, "User-Presets sollten gelöscht sein")
        #expect(builtIns.count == 2, "Seeder sollte beide Built-Ins neu anlegen")

        // Aufräumen
        for key in AppResetter.userDefaultsKeys {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }


    /// Regressions-Test: `autoUpdateCheckEnabled`-Key ist im Reset-Set.
    /// Sonst behält nach Reset eine alte Opt-Out-Präferenz Bestand.
    @Test("userDefaultsKeys enthält autoUpdateCheckEnabled")
    func userDefaultsKeysIncludeAutoUpdateCheck() {
        #expect(
            AppResetter.userDefaultsKeys.contains("de.jeskekox.Wipely.settings.autoUpdateCheckEnabled"),
            "autoUpdateCheckEnabled-Schlüssel fehlt im Reset-Set"
        )
    }


    // MARK: - F-14 Notification-Bridge

    /// Reset postet die `wipelyAutoUpdatePreferenceChanged`-Notification,
    /// damit ein laufender WipelyUpdater die neue Default-Präferenz
    /// live übernimmt. Ohne diesen Post hängt Sparkle bis App-Restart
    /// im alten State.
    @Test("Reset postet wipelyAutoUpdatePreferenceChanged-Notification")
    func resetPostsAutoUpdateNotification() throws {
        let container = try makeContainer()
        let defaults = makeDefaults()
        let settings = AppSettings()

        // Synchroner Observer ohne Queue: `addObserver(...)` mit nil-queue
        // ruft den Block direkt im Post-Call-Frame auf — kein Race.
        final class FlagBox: @unchecked Sendable { var value = false }
        let box = FlagBox()
        let observer = NotificationCenter.default.addObserver(
            forName: .wipelyAutoUpdatePreferenceChanged,
            object: nil,
            queue: nil
        ) { _ in
            box.value = true
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        AppResetter.resetAll(
            context: container.mainContext,
            settings: settings,
            defaults: defaults
        )

        #expect(box.value == true,
                "wipelyAutoUpdatePreferenceChanged-Notification muss vom Reset gepostet werden")

        for key in AppResetter.userDefaultsKeys {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}
