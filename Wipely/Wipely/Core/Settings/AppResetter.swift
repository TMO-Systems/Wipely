//
//  AppResetter.swift
//  Wipely › Core › Settings
//
//  Zentraler Reset-Helfer. Räumt drei Persistenz-Schichten auf einen
//  Rutsch ab, damit ein Beta-Tester mit einem Klick wieder bei „Null"
//  startet — nützlich zum Reproduzieren von Bugs und zum Nach-Testen
//  des Onboarding-Flows.
//
//  WAS GELÖSCHT WIRD
//    1. Alle UserDefaults-Keys von Wipely (Settings, Onboarding-Flag,
//       Year-in-Review-Flag)
//    2. Alle `CleaningSession`-Einträge (Reinigungs-Log)
//    3. Alle `UserPreset` + `UserPhaseStep` (User-Presets + Built-Ins)
//
//  NACH DEM RESET
//  Der Caller ruft unmittelbar danach `PresetSeeder.seedIfNeeded` auf
//  (passiert automatisch beim nächsten MainWindow-Erscheinen), damit die
//  Built-In-Presets frisch angelegt werden. Onboarding-Flag ist auf
//  false → der User landet im Willkommen-Step.
//
//  SICHERHEIT
//  Keine-Freundlich: Die Settings-UI muss einen Confirm-Dialog vorschalten;
//  hier machen wir das nicht, weil ein reiner Datenlöscher keine
//  Bestätigungsaufgabe hat. Tests nutzen die Methode direkt.
//

import Foundation
import SwiftData
import os


enum AppResetter {

    /// Alle Wipely-UserDefaults-Keys. Wird auch von AppSettingsTests +
    /// YearInReviewViewModelTests fürs Test-Setup wiederverwendet, damit
    /// wir die Keys nur an einer Stelle pflegen.
    static let userDefaultsKeys: [String] = [
        "de.jeskekox.Wipely.settings.chargerCycleEnabled",
        "de.jeskekox.Wipely.settings.autostartEnabled",
        "de.jeskekox.Wipely.settings.hasCompletedOnboarding",
        "de.jeskekox.Wipely.settings.lastYearInReviewShownFor",
        "de.jeskekox.Wipely.settings.preferredLanguage",
        "de.jeskekox.Wipely.settings.menuBarExtraEnabled",
        "de.jeskekox.Wipely.settings.autoUpdateCheckEnabled",
        "de.jeskekox.Wipely.settings.appearanceMode",
        "de.jeskekox.Wipely.settings.theme",
    ]


    /// Führt den Hard-Reset durch. Nach Ausführung:
    ///   - UserDefaults = leer (Wipely-Keys)
    ///   - SwiftData = keine Sessions, keine Presets
    ///   - AppSettings-Instanz wird „neu gelesen" (didSet triggert nicht,
    ///     weil wir die Properties direkt anfassen — siehe Kommentar unten)
    @MainActor
    static func resetAll(
        context: ModelContext,
        settings: AppSettings,
        defaults: UserDefaults = .standard
    ) {
        WipelyLogger.app.info("AppResetter: Hard-Reset gestartet")

        // 1. UserDefaults
        for key in userDefaultsKeys {
            defaults.removeObject(forKey: key)
        }

        // 2. AppSettings-Observable-Properties auf Defaults zurück. Wichtig,
        // weil `@Observable` sonst weiter die alten Werte hält, bis ein
        // Neu-Laden passiert. Die didSet-Blöcke schreiben dabei zwar zurück
        // in UserDefaults, aber das ist identisch mit dem Default-Setup
        // beim ersten Start — konsistenter Zustand.
        settings.chargerCycleEnabled = true
        settings.autostartEnabled = false  // triggert SMAppService-Deregister
        settings.hasCompletedOnboarding = false
        settings.lastYearInReviewShownFor = 0
        settings.preferredLanguage = .system  // räumt AppleLanguages-Override auf
        settings.menuBarExtraEnabled = false
        settings.autoUpdateCheckEnabled = true
        // F-14 (Audit Tranche 5): Updater muss vom Reset Wind bekommen,
        // sonst behält Sparkle die alte Präferenz bis App-Restart.
        NotificationCenter.default.post(
            name: .wipelyAutoUpdatePreferenceChanged,
            object: nil
        )
        settings.appearanceMode = .system
        settings.theme = .mint

        // 3. SwiftData: alle Sessions + Presets + Phase-Steps löschen.
        // `try?` jeweils, damit ein partieller Fehler nicht den ganzen
        // Reset abbricht — wir wollen best-effort möglichst viel abräumen.
        do {
            let sessions = try context.fetch(FetchDescriptor<CleaningSession>())
            for session in sessions { context.delete(session) }

            let steps = try context.fetch(FetchDescriptor<UserPhaseStep>())
            for step in steps { context.delete(step) }

            let presets = try context.fetch(FetchDescriptor<UserPreset>())
            for preset in presets { context.delete(preset) }

            try context.save()
            WipelyLogger.persistence.info(
                "AppResetter: \(sessions.count, privacy: .public) Sessions, \(presets.count, privacy: .public) Presets, \(steps.count, privacy: .public) Phase-Steps gelöscht"
            )
        } catch {
            WipelyLogger.persistence.error(
                "AppResetter: SwiftData-Cleanup fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
        }

        // 4. Built-Ins frisch säen, damit die App direkt wieder
        // startfähig ist (MainWindow hat sonst eine leere Preset-Query).
        PresetSeeder.seedIfNeeded(context: context)
    }
}
