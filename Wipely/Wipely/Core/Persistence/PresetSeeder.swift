//
//  PresetSeeder.swift
//  Wipely › Core › Persistence
//
//  Säht die Built-In-Presets (Schnellreinigung + Rundum-Pflege) beim ersten
//  App-Start in den SwiftData-Store. Idempotent: erkennt bestehende
//  Built-Ins am `builtInKey` und legt sie nicht doppelt an.
//
//  USAGE
//  Wird von `WipelyApp.sharedModelContainer`-Setup bzw. beim MainWindow-
//  Launch einmalig aufgerufen. Bei Schema-Migrationen (Phase 4/5) kann der
//  Seeder die Built-Ins auch später noch auffrischen, falls neue Defaults
//  dazukommen, ohne User-Anpassungen zu zerstören.
//

import Foundation
import SwiftData
import os


enum PresetSeeder {

    /// Built-In-Identifier (Raw-Strings im SwiftData-Store).
    enum Key {
        static let quickClean = "builtin.quickClean"
        static let fullClean  = "builtin.fullClean"
    }

    /// Sät — falls noch nicht vorhanden — die Built-In-Presets. Idempotent.
    /// Frischt außerdem Namen + Subtitle vorhandener Built-Ins auf die
    /// aktuelle Locale auf, damit Sprachwechsel in den Einstellungen auch
    /// an den Preset-Karten ankommen.
    @MainActor
    static func seedIfNeeded(context: ModelContext) {
        do {
            let existing = try context.fetch(FetchDescriptor<UserPreset>())
            let existingKeys = Set(existing.compactMap { $0.builtInKey })

            if !existingKeys.contains(Key.quickClean) {
                context.insert(makeQuickClean())
            }
            if !existingKeys.contains(Key.fullClean) {
                context.insert(makeFullClean())
            }

            // Nach dem Insert auch bestehende Built-Ins auf die aktuelle
            // Locale sync'en. Der Seeder kennt die Template-Werte für jeden
            // builtInKey; wir schreiben sie bei jedem Launch neu. Das
            // respektiert Sprachwechsel auf Kosten von User-Edits an
            // Built-In-Namen — bewusste MVP-Entscheidung: Built-Ins sind
            // vom Konzept her vordefinierte Modi, User-Custom-Modi sind
            // der Ort für freie Namen.
            refreshBuiltInLocalizations(in: existing)

            try context.save()
            WipelyLogger.persistence.info(
                "PresetSeeder: \(existing.count, privacy: .public) Presets vorhanden, Built-Ins abgesichert"
            )
        } catch {
            WipelyLogger.persistence.error(
                "PresetSeeder fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
        }
    }


    /// Frischt Name und Subtitle der Built-In-Presets auf die aktuelle
    /// Locale auf. Lässt User-Presets (isBuiltIn == false) in Ruhe.
    @MainActor
    private static func refreshBuiltInLocalizations(in presets: [UserPreset]) {
        for preset in presets where preset.isBuiltIn {
            guard let key = preset.builtInKey else { continue }
            let template: UserPreset
            switch key {
            case Key.quickClean: template = makeQuickClean()
            case Key.fullClean:  template = makeFullClean()
            default:             continue
            }
            // Nur schreiben, wenn sich was ändert — vermeidet unnötige
            // SwiftData-Change-Tracking-Zyklen.
            if preset.name != template.name { preset.name = template.name }
            if preset.subtitle != template.subtitle { preset.subtitle = template.subtitle }
        }
    }

    /// Stellt ein Built-In auf seine Original-Werte zurück. Bei User-
    /// Presets wirft die Funktion nichts — sie tut einfach nichts.
    @MainActor
    static func resetToDefault(_ preset: UserPreset, in context: ModelContext) {
        guard let key = preset.builtInKey else { return }

        let template: UserPreset = {
            switch key {
            case Key.quickClean: return makeQuickClean()
            case Key.fullClean:  return makeFullClean()
            default:             return preset  // unbekannter Key → no-op
            }
        }()

        preset.name = template.name
        preset.subtitle = template.subtitle
        preset.iconName = template.iconName
        preset.sortOrder = template.sortOrder

        // Alte Phasen entfernen, frische einfügen
        for phase in (preset.phases ?? []) {
            context.delete(phase)
        }
        preset.phases = template.phases

        do {
            try context.save()
            WipelyLogger.persistence.info("Preset \(key, privacy: .public) auf Default zurückgesetzt")
        } catch {
            WipelyLogger.persistence.error(
                "Preset-Reset fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
        }
    }


    // MARK: - Built-In-Fabriken

    private static func makeQuickClean() -> UserPreset {
        let preset = UserPreset(
            name: String(localized: "Schnellreinigung"),
            subtitle: String(localized: "60 Sekunden · Tastatur + Trackpad"),
            iconName: "sparkles",
            isBuiltIn: true,
            sortOrder: 0,
            builtInKey: Key.quickClean
        )
        preset.phases = [
            UserPhaseStep(kind: .tastatur, duration: 60, order: 0)
        ]
        return preset
    }

    private static func makeFullClean() -> UserPreset {
        let preset = UserPreset(
            name: String(localized: "Rundum-Pflege"),
            subtitle: String(localized: "3 Minuten · Tastatur, Trackpad, Display"),
            iconName: "wand.and.stars",
            isBuiltIn: true,
            sortOrder: 1,
            builtInKey: Key.fullClean
        )
        preset.phases = [
            UserPhaseStep(kind: .tastatur, duration: 60, order: 0),
            UserPhaseStep(kind: .trackpad, duration: 45, order: 1),
            UserPhaseStep(kind: .display,  duration: 75, order: 2)
        ]
        return preset
    }
}
