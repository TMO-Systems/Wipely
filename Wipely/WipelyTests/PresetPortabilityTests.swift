//
//  PresetPortabilityTests.swift
//  WipelyTests
//
//  Tests für Export/Import einzelner Presets als JSON.
//

import Testing
import Foundation
import SwiftData
@testable import Wipely


@Suite("PresetPortability — JSON Roundtrip")
@MainActor
struct PresetPortabilityTests {

    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(
            for: UserPreset.self, UserPhaseStep.self, CleaningSession.self,
            configurations: config
        )
    }

    @Test("Roundtrip: exportiert und reimportiert einen User-Preset verlustfrei")
    func roundtrip() throws {
        let container = try makeContainer()
        let context = container.mainContext

        // Quell-Preset anlegen
        let original = UserPreset(
            name: "Mein Modus",
            subtitle: "Custom",
            iconName: "drop.fill",
            isBuiltIn: false,
            sortOrder: 5
        )
        context.insert(original)
        let phase1 = UserPhaseStep(kind: .tastatur, duration: 60, order: 0)
        let phase2 = UserPhaseStep(kind: .display, duration: 90, order: 1)
        context.insert(phase1)
        context.insert(phase2)
        phase1.preset = original
        phase2.preset = original

        let exported = try PresetPortability.exportJSON(preset: original)
        let reimported = try PresetPortability.importJSON(
            data: exported,
            into: context,
            nextSortOrder: 10
        )

        #expect(reimported.name == "Mein Modus")
        #expect(reimported.subtitle == "Custom")
        #expect(reimported.iconName == "drop.fill")
        #expect(reimported.isBuiltIn == false)  // egal was original war: User
        #expect(reimported.sortOrder == 10)
        #expect(reimported.phases?.count == 2)

        let sorted = reimported.sortedPhases
        #expect(sorted[0].kind == .tastatur)
        #expect(sorted[0].duration == 60)
        #expect(sorted[1].kind == .display)
        #expect(sorted[1].duration == 90)
    }

    @Test("Import eines Built-In-Exports landet als User-Preset")
    func builtInBecomesUserPreset() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let builtIn = UserPreset(
            name: "Schnellreinigung",
            subtitle: "Default",
            iconName: "sparkles",
            isBuiltIn: true,
            sortOrder: 0,
            builtInKey: PresetSeeder.Key.quickClean
        )
        context.insert(builtIn)
        let phase = UserPhaseStep(kind: .tastatur, duration: 60, order: 0)
        context.insert(phase)
        phase.preset = builtIn

        let json = try PresetPortability.exportJSON(preset: builtIn)
        let imported = try PresetPortability.importJSON(
            data: json,
            into: context,
            nextSortOrder: 99
        )

        #expect(imported.isBuiltIn == false)
        #expect(imported.builtInKey == nil)
        #expect(imported.name == "Schnellreinigung")
    }

    @Test("Unsupported-Version wird sauber rejected")
    func unsupportedVersion() throws {
        let container = try makeContainer()
        let context = container.mainContext

        // JSON mit Version 99 ins Format patchen
        let futureJSON = """
        {
          "wipelyPresetVersion": 99,
          "name": "Future",
          "subtitle": "From tomorrow",
          "iconName": "drop.fill",
          "phases": [
            { "kind": "tastatur", "duration": 60, "order": 0 }
          ]
        }
        """.data(using: .utf8)!

        #expect(throws: PresetPortability.ImportError.self) {
            try PresetPortability.importJSON(data: futureJSON, into: context, nextSortOrder: 0)
        }
    }

    @Test("Preset ohne Phasen wird rejected")
    func noPhasesRejected() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let emptyJSON = """
        {
          "wipelyPresetVersion": 1,
          "name": "Leer",
          "subtitle": "",
          "iconName": "drop.fill",
          "phases": []
        }
        """.data(using: .utf8)!

        #expect(throws: PresetPortability.ImportError.self) {
            try PresetPortability.importJSON(data: emptyJSON, into: context, nextSortOrder: 0)
        }
    }

    @Test("Vorschlags-Dateiname enthält Präfix + Endung")
    func suggestedFilename() {
        let preset = UserPreset(name: "Mein Modus", subtitle: "", iconName: "drop.fill")
        let filename = PresetPortability.suggestedFilename(for: preset)
        #expect(filename.hasPrefix("wipely-"))
        #expect(filename.hasSuffix(".json"))
    }

    @Test("Slashes und Doppelpunkte werden aus dem Dateinamen entfernt")
    func filenameSanitization() {
        let preset = UserPreset(name: "Mein/Modus: 10/2025", subtitle: "", iconName: "drop.fill")
        let filename = PresetPortability.suggestedFilename(for: preset)
        #expect(!filename.contains("/"))
        #expect(!filename.contains(":"))
    }

    @Test("Dauer-Werte außerhalb des Stepper-Bereichs werden geclamp't")
    func durationClamping() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let extremeJSON = """
        {
          "wipelyPresetVersion": 1,
          "name": "Extreme",
          "subtitle": "",
          "iconName": "drop.fill",
          "phases": [
            { "kind": "tastatur", "duration": 9999, "order": 0 },
            { "kind": "trackpad", "duration": 1, "order": 1 }
          ]
        }
        """.data(using: .utf8)!

        let imported = try PresetPortability.importJSON(data: extremeJSON, into: context, nextSortOrder: 0)
        let sorted = imported.sortedPhases
        #expect(sorted[0].duration == 600)   // clamp obere Grenze
        #expect(sorted[1].duration == 5)     // clamp untere Grenze
    }
}
