//
//  AppSettingsTests.swift
//  WipelyTests
//
//  Tests für AppSettings-Persistenz und Default-Werte. Nutzen ein frisches
//  Test-UserDefaults-Suite, damit wir die echte App-Settings nicht
//  anfassen.
//

import Testing
import Foundation
@testable import Wipely


/// `.serialized`: Tests schreiben direkt in `UserDefaults.standard`
/// (`AppleLanguages`-Override, Wipely-Settings-Keys). Parallel-Läufe
/// würden sich gegenseitig den State unter dem Stuhl wegziehen.
@Suite("AppSettings — Defaults + Persistenz", .serialized)
@MainActor
struct AppSettingsTests {

    /// Aufräumen vor jedem Test: alle Wipely-Keys aus UserDefaults entfernen,
    /// damit jede Test-Instanz bei null-State startet.
    private func clearDefaults() {
        let keys = [
            "de.jeskekox.Wipely.settings.chargerCycleEnabled",
            "de.jeskekox.Wipely.settings.autostartEnabled",
            "de.jeskekox.Wipely.settings.hasCompletedOnboarding",
            "de.jeskekox.Wipely.settings.lastYearInReviewShownFor",
            "de.jeskekox.Wipely.settings.preferredLanguage",
            "de.jeskekox.Wipely.settings.menuBarExtraEnabled",
            "de.jeskekox.Wipely.settings.appearanceMode",
            "de.jeskekox.Wipely.settings.theme",
            "AppleLanguages",  // override-key, gegen Residuum aus früheren Läufen
        ]
        for key in keys {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    @Test("Default-Werte bei frischem Start")
    func defaultValues() {
        clearDefaults()

        let settings = AppSettings()
        #expect(settings.chargerCycleEnabled == true)
        #expect(settings.autostartEnabled == false)
        #expect(settings.hasCompletedOnboarding == false)
        #expect(settings.lastYearInReviewShownFor == 0)
        #expect(settings.preferredLanguage == .system)
        #expect(settings.appearanceMode == .system)
        #expect(settings.theme == .mint)

        clearDefaults()
    }

    @Test("hasCompletedOnboarding wird persistiert")
    func onboardingFlagPersists() {
        clearDefaults()

        do {
            let settings = AppSettings()
            settings.hasCompletedOnboarding = true
        }
        let settings2 = AppSettings()
        #expect(settings2.hasCompletedOnboarding == true)

        clearDefaults()
    }

    @Test("chargerCycleEnabled wird in UserDefaults persistiert")
    func chargerCyclePersists() {
        clearDefaults()

        do {
            let settings = AppSettings()
            settings.chargerCycleEnabled = false
        }
        // Settings deallociert, neue Instanz sollte den Wert lesen
        let settings2 = AppSettings()
        #expect(settings2.chargerCycleEnabled == false)

        clearDefaults()
    }

    @Test("theme wird persistiert")
    func themePersists() {
        clearDefaults()

        do {
            let settings = AppSettings()
            settings.theme = .ocean
        }
        let settings2 = AppSettings()
        #expect(settings2.theme == .ocean)

        settings2.theme = .mint
        let settings3 = AppSettings()
        #expect(settings3.theme == .mint)

        clearDefaults()
    }

    @Test("appearanceMode wird persistiert")
    func appearanceModePersists() {
        clearDefaults()

        do {
            let settings = AppSettings()
            settings.appearanceMode = .dark
        }
        let settings2 = AppSettings()
        #expect(settings2.appearanceMode == .dark)

        settings2.appearanceMode = .light
        let settings3 = AppSettings()
        #expect(settings3.appearanceMode == .light)

        settings3.appearanceMode = .system
        let settings4 = AppSettings()
        #expect(settings4.appearanceMode == .system)

        clearDefaults()
    }

    @Test("preferredLanguage wird in UserDefaults persistiert")
    func preferredLanguagePersists() {
        clearDefaults()

        do {
            let settings = AppSettings()
            settings.preferredLanguage = .english
        }
        // Neu-Instanz soll .english lesen
        let settings2 = AppSettings()
        #expect(settings2.preferredLanguage == .english)

        settings2.preferredLanguage = .system
        let settings3 = AppSettings()
        #expect(settings3.preferredLanguage == .system)

        clearDefaults()
    }

    @Test("preferredLanguage = .english schreibt AppleLanguages-Override")
    func preferredLanguageWritesOverride() {
        clearDefaults()

        let settings = AppSettings()
        settings.preferredLanguage = .english

        // `array(forKey:)` liest die Persistent-Domain des UserDefaults-
        // Stacks. Der Wert kommt vom didSet-Write, nicht vom macOS-
        // System — Gleichheits-Check ist ausreichend robust. UK-Englisch
        // nutzt `en-GB` als Primär-Preference mit `en` als Fallback.
        let written = UserDefaults.standard.array(forKey: "AppleLanguages") as? [String]
        #expect(written?.first == "en-GB")
        #expect(written?.contains("en") == true)

        clearDefaults()
    }

    @Test("preferredLanguage = .system räumt AppleLanguages auf")
    func preferredLanguageSystemClearsOverride() {
        clearDefaults()

        let settings = AppSettings()
        settings.preferredLanguage = .german  // erst setzen
        settings.preferredLanguage = .system  // dann zurücknehmen

        // Wichtig: `object(forKey:)` zeigt den gemergten Wert; zum
        // Verifizieren lesen wir direkt den User-Persistent-Domain.
        let userDomain = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "wipely.test")
        let override = userDomain?["AppleLanguages"]
        #expect(override == nil)

        clearDefaults()
    }

    @Test("Explizit auf true gesetzte Werte werden gelesen")
    func explicitTruePersists() {
        clearDefaults()

        let settings = AppSettings()
        settings.chargerCycleEnabled = false
        settings.chargerCycleEnabled = true

        let settings2 = AppSettings()
        #expect(settings2.chargerCycleEnabled == true)

        clearDefaults()
    }


    // MARK: - D3 Auto-Update-Check-Toggle (Audit-Tranche 5)

    /// Default ist `true` — Sicherheits-Updates wichtiger als
    /// theoretischer GDPR-Hint pro Tag. Wer das nicht will, opt-outet
    /// bewusst.
    @Test("autoUpdateCheckEnabled default ist true")
    func autoUpdateDefault() {
        clearDefaults()
        UserDefaults.standard.removeObject(forKey: "de.jeskekox.Wipely.settings.autoUpdateCheckEnabled")

        let settings = AppSettings()
        #expect(settings.autoUpdateCheckEnabled == true)

        clearDefaults()
    }


    /// Toggle wird persistiert + beim Neustart der App-Settings-Instanz
    /// korrekt gelesen (also tatsächlich im UserDefaults-Plist gelandet,
    /// nicht nur in-memory gesetzt).
    @Test("autoUpdateCheckEnabled persistiert über AppSettings-Reload")
    func autoUpdatePersists() {
        clearDefaults()

        let settings = AppSettings()
        settings.autoUpdateCheckEnabled = false

        let settings2 = AppSettings()
        #expect(settings2.autoUpdateCheckEnabled == false, "Opt-Out muss App-Restart überleben")

        // Und zurück
        settings2.autoUpdateCheckEnabled = true
        let settings3 = AppSettings()
        #expect(settings3.autoUpdateCheckEnabled == true)

        clearDefaults()
        UserDefaults.standard.removeObject(forKey: "de.jeskekox.Wipely.settings.autoUpdateCheckEnabled")
    }


    /// Notification-Name muss stabil bleiben — eine Umbenennung würde
    /// die Bridge SettingsView ↔ WipelyUpdater stillschweigend zerreißen.
    /// Test-Schutz gegen versehentliche Renames.
    @Test("Notification-Name für Update-Toggle ist stabil")
    func notificationNameIsStable() {
        #expect(Notification.Name.wipelyAutoUpdatePreferenceChanged.rawValue
                == "de.jeskekox.Wipely.autoUpdatePreferenceChanged")
    }
}
