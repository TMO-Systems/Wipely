//
//  AppSettings.swift
//  Wipely › Core › Settings
//
//  App-weite User-Einstellungen. Persistiert via UserDefaults (nicht
//  SwiftData — Settings sind simple Key-Value-Daten, kein Overkill nötig).
//
//  @OBSERVABLE + UserDefaults
//  Jede Property ist stored (damit @Observable sie tracken kann) und hat
//  einen didSet-Block, der den Wert zurück in UserDefaults schreibt.
//  Der Konstruktor liest initial aus UserDefaults mit sinnvollen Defaults
//  als Fallback.
//
//  MVP-SCOPE
//  Nur die drei Toggles + Autostart, die bewusst gewünscht sind. Weitere
//  Settings (Audio, Guidance-Level) kommen bei Bedarf post-V1.0.
//  Scope-Disziplin zahlt sich aus.
//

import Foundation
import AppKit
import os


@MainActor
@Observable
final class AppSettings {

    // MARK: Observable Properties

    /// Ob der Ladekabel-Zyklus als Unlock erkannt wird.
    var chargerCycleEnabled: Bool {
        didSet { UserDefaults.standard.set(chargerCycleEnabled, forKey: Keys.chargerCycleEnabled) }
    }

    /// Ob Wipely automatisch mit macOS starten soll.
    /// didSet triggert zusätzlich die echte SMAppService-Registrierung.
    var autostartEnabled: Bool {
        didSet {
            UserDefaults.standard.set(autostartEnabled, forKey: Keys.autostartEnabled)
            applyAutostart()
        }
    }

    /// Ob das Onboarding-Wizard bereits durchlaufen wurde. Solange false,
    /// zeigt die App beim Start den `OnboardingView` statt Hauptfenster /
    /// Permission-Gate. Wird ausschließlich vom Wizard am Ende auf true
    /// gesetzt.
    var hasCompletedOnboarding: Bool {
        didSet {
            UserDefaults.standard.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding)
            // Explizites synchronize ist technisch deprecated, aber hilft
            // in sandboxed Dev-Builds zuverlässig gegen Daten-Verlust
            // bei abrupten Prozess-Ende (Xcode-Stop statt ⌘Q). Kostet
            // nichts im Erfolgsfall.
            UserDefaults.standard.synchronize()
            WipelyLogger.app.info(
                "hasCompletedOnboarding → \(self.hasCompletedOnboarding, privacy: .public) (old: \(oldValue, privacy: .public)), persistiert=\(UserDefaults.standard.bool(forKey: Keys.hasCompletedOnboarding), privacy: .public)"
            )
        }
    }

    /// Letztes Kalenderjahr, in dem der Jahresrückblick-Dialog dem User
    /// gezeigt wurde. 0 = noch nie. Wird vom Rückblick-ViewModel gesetzt,
    /// sobald der User den Dialog schließt, damit pro Jahreswechsel höchstens
    /// einmal aufgepoppt wird.
    var lastYearInReviewShownFor: Int {
        didSet {
            UserDefaults.standard.set(lastYearInReviewShownFor, forKey: Keys.lastYearInReviewShownFor)
        }
    }

    /// Bevorzugte App-Sprache. `.system` (Default) folgt den macOS-
    /// Systemeinstellungen. `.german` / `.english` / … erzwingen eine
    /// spezifische Sprache unabhängig vom System. Greift per
    /// `AppleLanguages`-Override in UserDefaults — das wird nur beim
    /// App-Launch gelesen, ein Wechsel erfordert daher einen Neustart.
    /// Die Settings-UI bietet dafür einen „Jetzt neu starten"-Button.
    var preferredLanguage: PreferredLanguage {
        didSet {
            UserDefaults.standard.set(preferredLanguage.rawValue, forKey: Keys.preferredLanguage)
            applyAppleLanguagesOverride()
        }
    }

    /// Ob Wipely ein Icon in der macOS-Menüleiste anzeigen soll. Praktisch
    /// zusammen mit Autostart: Wipely läuft unsichtbar im Hintergrund,
    /// aber ein Klick aufs Menü-Icon reaktiviert das Hauptfenster sofort.
    /// Default aus, damit der macOS-Menübalken nicht ohne User-Zustimmung
    /// belegt wird.
    var menuBarExtraEnabled: Bool {
        didSet {
            UserDefaults.standard.set(menuBarExtraEnabled, forKey: Keys.menuBarExtraEnabled)
        }
    }

    /// Ob Wipely beim Start und im 24-h-Rhythmus auf neue Versionen
    /// prüft (Sparkle-Auto-Check). Default: an — Sicherheits-Updates
    /// sind wichtig. Ein Update-Check ist ein HTTP-Call mit IP und
    /// User-Agent und damit Datenverarbeitung im Sinne der DSGVO. Wer
    /// das vermeiden will, kann hier opt-outen und nur noch manuell
    /// via Menü „Nach Updates suchen…" prüfen.
    /// (Enterprise-Audit D3.)
    var autoUpdateCheckEnabled: Bool {
        didSet {
            UserDefaults.standard.set(autoUpdateCheckEnabled, forKey: Keys.autoUpdateCheckEnabled)
        }
    }

    /// Hell/Dunkel-Override der App. `.system` folgt der macOS-Einstellung
    /// und ist Default. `.light`/`.dark` erzwingen das Schema unabhängig.
    /// Architektur-offen für spätere Themes (Ocean, Forest …) — siehe
    /// `Core/Appearance/AppearanceMode.swift`.
    ///
    /// `didSet` setzt zusätzlich `NSApp.appearance` direkt, weil
    /// SwiftUI's `.preferredColorScheme(nil)` beim Wechsel System→Dark
    /// einzelne Text-Views im alten ColorScheme gecacht behält. Der
    /// AppKit-Weg aktualisiert alle nachkommenden Farbauflösungen sofort.
    var appearanceMode: AppearanceMode {
        didSet {
            UserDefaults.standard.set(appearanceMode.rawValue, forKey: Keys.appearanceMode)
            applyAppearanceToNSApp()
        }
    }

    /// Farb-Theme (Akzentfarbe). Unabhängig vom Hell/Dunkel-Modus —
    /// jedes Theme liefert Light- und Dark-Varianten, die beide
    /// AAA-Kontrast erfüllen. Default: Mint (Wipely-Stamm-Farbe).
    var theme: Theme {
        didSet {
            UserDefaults.standard.set(theme.rawValue, forKey: Keys.theme)
        }
    }


    // MARK: Streak & Engagement

    /// Anzahl verfügbarer Streak-Freezes. Ein Freeze rettet einen Tag
    /// ohne Reinigung — die Streak bleibt bestehen, statt zu reißen.
    /// Wird automatisch verbraucht, wenn der `StreakCalculator` einen
    /// fehlenden Tag erkennt und mindestens ein Freeze verfügbar ist.
    /// Earn-Logik: alle 7 erreichten Streak-Tage erhält der User einen
    /// neuen Freeze, gedeckelt bei 2 (Duolingo-inspiriert, kein Hoarden).
    var streakFreezesAvailable: Int {
        didSet {
            UserDefaults.standard.set(streakFreezesAvailable, forKey: Keys.streakFreezesAvailable)
        }
    }

    /// Tage (auf 00:00 normalisiert), an denen ein Freeze eingelöst
    /// wurde. Damit ist die Streak-Berechnung deterministisch und
    /// reversibel: derselbe `CleaningSession`-Datenstand + dieselben
    /// `frozenDays` ergeben immer dieselbe Streak.
    /// Persistiert als Array von ISO-Date-Strings in UserDefaults.
    var streakFrozenDays: [Date] {
        didSet {
            let strings = streakFrozenDays.map { ISO8601DateFormatter.dayString(from: $0) }
            UserDefaults.standard.set(strings, forKey: Keys.streakFrozenDays)
        }
    }

    /// Längste je erreichte Streak (in Tagen). Wird live nachgezogen,
    /// wenn die aktuelle Streak die alte überschreitet — damit auch nach
    /// einem Streak-Bruch der Rekord erhalten bleibt.
    var longestStreakEver: Int {
        didSet {
            UserDefaults.standard.set(longestStreakEver, forKey: Keys.longestStreakEver)
        }
    }

    /// Cache der freigeschalteten Badges (raw-strings), inkl. Datum
    /// der ersten Erreichung. Damit zeigen wir „freigeschaltet am
    /// 12. April 2026" stabil — auch wenn der User später Sessions
    /// löscht, bleibt der ursprüngliche Unlock erhalten.
    /// Format: `["badgeRawValue": Date]`
    var unlockedBadges: [String: Date] {
        didSet {
            // Codable-Roundtrip via JSON, damit UserDefaults sauber speichert.
            if let data = try? JSONEncoder().encode(unlockedBadges) {
                UserDefaults.standard.set(data, forKey: Keys.unlockedBadges)
            }
        }
    }

    /// Tage, die im letzten Auto-Freeze-Batch eingelöst wurden. Wird
    /// vom `StatisticsViewModel.refresh(...)` befüllt, sobald der
    /// `StreakCalculator` Freezes konsumiert. Erlaubt dem User, die
    /// Auto-Einlösung manuell rückgängig zu machen, falls er den Streak
    /// lieber „ehrlich" halten möchte. Leer = nichts zum Rückgängig-Machen.
    var lastAutoFreezeBatch: [Date] {
        didSet {
            let strings = lastAutoFreezeBatch.map { ISO8601DateFormatter.dayString(from: $0) }
            UserDefaults.standard.set(strings, forKey: Keys.lastAutoFreezeBatch)
        }
    }

    /// Zeitstempel der letzten Auto-Freeze-Einlösung. Der „Rückgängig"-
    /// Button verschwindet automatisch, wenn diese mehr als 7 Tage zurück
    /// liegt — alte Einlösungen rückwirkend zu kassieren würde sich falsch
    /// anfühlen, weil der User sie zwischenzeitlich akzeptiert hat.
    var lastAutoFreezeAppliedAt: Date? {
        didSet {
            if let date = lastAutoFreezeAppliedAt {
                UserDefaults.standard.set(date, forKey: Keys.lastAutoFreezeAppliedAt)
            } else {
                UserDefaults.standard.removeObject(forKey: Keys.lastAutoFreezeAppliedAt)
            }
        }
    }


    // MARK: iCloud-Sync

    /// Ob das Session-Log per CloudKit-Mirroring zwischen Geräten
    /// synchronisiert wird. Default `false` (Privacy-First — wir
    /// synchronisieren niemals ohne explizite User-Zustimmung).
    ///
    /// **Wichtig:** Der ModelContainer wird einmal beim App-Start auf
    /// Basis dieses Flags konfiguriert. Toggle wechselt zwingend einen
    /// App-Neustart aus — die Settings-UI zeigt einen entsprechenden
    /// Hinweis und einen „Jetzt neu starten"-Button.
    var iCloudSyncEnabled: Bool {
        didSet {
            UserDefaults.standard.set(iCloudSyncEnabled, forKey: Keys.iCloudSyncEnabled)
        }
    }


    // MARK: Backup-Undo

    /// Datei-Pfad zum Pre-Import-Snapshot der zuletzt durchgeführten
    /// Backup-Import-Operation. Erlaubt dem User, einen versehentlichen
    /// Import rückgängig zu machen. Nil = aktuell kein Undo verfügbar.
    var lastBackupSnapshotPath: String? {
        didSet {
            if let path = lastBackupSnapshotPath {
                UserDefaults.standard.set(path, forKey: Keys.lastBackupSnapshotPath)
            } else {
                UserDefaults.standard.removeObject(forKey: Keys.lastBackupSnapshotPath)
            }
        }
    }

    /// Zeitstempel des letzten Pre-Import-Snapshots. Der Undo-Button
    /// verschwindet aus den Settings, wenn dieser Wert älter als 7 Tage
    /// ist — analog zum Auto-Freeze-Undo-Fenster: ältere Imports hat
    /// der User implizit akzeptiert, indem er sie nicht zurückgenommen
    /// hat.
    var lastBackupSnapshotAt: Date? {
        didSet {
            if let date = lastBackupSnapshotAt {
                UserDefaults.standard.set(date, forKey: Keys.lastBackupSnapshotAt)
            } else {
                UserDefaults.standard.removeObject(forKey: Keys.lastBackupSnapshotAt)
            }
        }
    }


    // MARK: Init

    init() {
        // Beim ersten Start: keine Werte in UserDefaults → fallback auf Defaults.
        // `object(forKey:) as? Bool` statt `bool(forKey:)`, damit wir zwischen
        // "nicht gesetzt" und "explizit false" unterscheiden können.
        self.chargerCycleEnabled = (UserDefaults.standard.object(forKey: Keys.chargerCycleEnabled) as? Bool) ?? true
        self.autostartEnabled = (UserDefaults.standard.object(forKey: Keys.autostartEnabled) as? Bool) ?? false
        self.hasCompletedOnboarding = (UserDefaults.standard.object(forKey: Keys.hasCompletedOnboarding) as? Bool) ?? false
        self.lastYearInReviewShownFor = (UserDefaults.standard.object(forKey: Keys.lastYearInReviewShownFor) as? Int) ?? 0

        let storedLang = UserDefaults.standard.string(forKey: Keys.preferredLanguage) ?? PreferredLanguage.system.rawValue
        self.preferredLanguage = PreferredLanguage(rawValue: storedLang) ?? .system
        self.menuBarExtraEnabled = (UserDefaults.standard.object(forKey: Keys.menuBarExtraEnabled) as? Bool) ?? false
        self.autoUpdateCheckEnabled = (UserDefaults.standard.object(forKey: Keys.autoUpdateCheckEnabled) as? Bool) ?? true

        let storedAppearance = UserDefaults.standard.string(forKey: Keys.appearanceMode) ?? AppearanceMode.system.rawValue
        self.appearanceMode = AppearanceMode(rawValue: storedAppearance) ?? .system

        let storedTheme = UserDefaults.standard.string(forKey: Keys.theme) ?? Theme.mint.rawValue
        self.theme = Theme(rawValue: storedTheme) ?? .mint

        self.streakFreezesAvailable = (UserDefaults.standard.object(forKey: Keys.streakFreezesAvailable) as? Int) ?? 0
        let frozenStrings = UserDefaults.standard.stringArray(forKey: Keys.streakFrozenDays) ?? []
        self.streakFrozenDays = frozenStrings.compactMap { ISO8601DateFormatter.day(from: $0) }
        self.longestStreakEver = (UserDefaults.standard.object(forKey: Keys.longestStreakEver) as? Int) ?? 0
        if let badgeData = UserDefaults.standard.data(forKey: Keys.unlockedBadges),
           let decoded = try? JSONDecoder().decode([String: Date].self, from: badgeData) {
            self.unlockedBadges = decoded
        } else {
            self.unlockedBadges = [:]
        }

        let batchStrings = UserDefaults.standard.stringArray(forKey: Keys.lastAutoFreezeBatch) ?? []
        self.lastAutoFreezeBatch = batchStrings.compactMap { ISO8601DateFormatter.day(from: $0) }
        self.lastAutoFreezeAppliedAt = UserDefaults.standard.object(forKey: Keys.lastAutoFreezeAppliedAt) as? Date

        self.iCloudSyncEnabled = (UserDefaults.standard.object(forKey: Keys.iCloudSyncEnabled) as? Bool) ?? false

        self.lastBackupSnapshotPath = UserDefaults.standard.string(forKey: Keys.lastBackupSnapshotPath)
        self.lastBackupSnapshotAt = UserDefaults.standard.object(forKey: Keys.lastBackupSnapshotAt) as? Date

        WipelyLogger.app.info(
            "AppSettings geladen: onboarding=\(self.hasCompletedOnboarding, privacy: .public), lang=\(self.preferredLanguage.rawValue, privacy: .public)"
        )

        // Initial beim App-Start: gespeicherten Appearance-Mode auf
        // NSApp anwenden, damit die erste Render-Session sofort im
        // richtigen Light/Dark läuft. `didSet` feuert im Initializer
        // nicht automatisch — deshalb explizit.
        applyAppearanceToNSApp()
    }


    // MARK: - Autostart-Sync

    /// Synchronisiert den UserDefault-Wert mit dem echten SMAppService-Status.
    /// Wird beim Toggle-Change und initial (optional) aufgerufen.
    private func applyAutostart() {
        do {
            try AutostartManager.setEnabled(autostartEnabled)
            WipelyLogger.app.info(
                "Autostart gesetzt auf \(self.autostartEnabled, privacy: .public)"
            )
        } catch {
            WipelyLogger.app.error(
                "Autostart-Umstellung fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
        }
    }


    // MARK: - Appearance-Anwendung

    /// Setzt `NSApp.appearance` entsprechend dem gewählten Modus. Dieser
    /// AppKit-Weg funktioniert zuverlässig mit dem SwiftUI-Text-Renderer,
    /// ohne das bekannte ColorScheme-Cache-Verhalten bei
    /// `.preferredColorScheme(nil)`. Für `.system` setzen wir auf nil,
    /// dann folgt die App wieder dem macOS-Global-Appearance.
    ///
    /// WICHTIG: Im `WipelyApp.init()` ist `NSApp` noch nicht aufgebaut
    /// (die globale `NSApplication`-Instanz wird erst *nach* der
    /// `App`-Initialisierung von SwiftUI angelegt). Ein Direktzugriff auf
    /// `NSApp.appearance` dort crasht mit einem Swift-Optional-Trap
    /// (IUO auf nil). Wir lösen das über `NSApplication.shared`, das die
    /// Instanz lazy anlegt. Zusätzlich dispatchen wir asynchron auf den
    /// Main-Queue — beim initialen Aufruf im Init stellt das sicher, dass
    /// SwiftUI den App-Aufbau zuerst abschließen kann, bevor wir
    /// Appearance setzen (ansonsten kann der erste Window-Build sich an
    /// eine noch nicht gesetzte Appearance binden).
    private func applyAppearanceToNSApp() {
        let mode = appearanceMode
        DispatchQueue.main.async {
            let app = NSApplication.shared
            switch mode {
            case .system:
                app.appearance = nil
            case .light:
                app.appearance = NSAppearance(named: .aqua)
            case .dark:
                app.appearance = NSAppearance(named: .darkAqua)
            }
            WipelyLogger.app.info("NSApp.appearance gesetzt auf \(mode.rawValue, privacy: .public)")
        }
    }


    // MARK: - Sprach-Override

    /// Schreibt (oder entfernt) die `AppleLanguages`-UserDefault, damit
    /// Wipely beim nächsten Start in der gewünschten Sprache rendert.
    /// macOS' Bundle-Resource-Loader liest diesen Key genau einmal beim
    /// Launch — daher der Neustart-Hinweis in der UI.
    private func applyAppleLanguagesOverride() {
        if let override = preferredLanguage.appleLanguageOverride {
            UserDefaults.standard.set(override, forKey: "AppleLanguages")
            let joined = override.joined(separator: ",")
            WipelyLogger.app.info("Sprach-Override: \(joined, privacy: .public)")
        } else {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
            WipelyLogger.app.info("Sprach-Override entfernt (System-Default)")
        }
    }


    // MARK: - Storage Keys (Private)

    private enum Keys {
        static let chargerCycleEnabled = "de.jeskekox.Wipely.settings.chargerCycleEnabled"
        static let autostartEnabled = "de.jeskekox.Wipely.settings.autostartEnabled"
        static let hasCompletedOnboarding = "de.jeskekox.Wipely.settings.hasCompletedOnboarding"
        static let lastYearInReviewShownFor = "de.jeskekox.Wipely.settings.lastYearInReviewShownFor"
        static let preferredLanguage = "de.jeskekox.Wipely.settings.preferredLanguage"
        static let menuBarExtraEnabled = "de.jeskekox.Wipely.settings.menuBarExtraEnabled"
        static let autoUpdateCheckEnabled = "de.jeskekox.Wipely.settings.autoUpdateCheckEnabled"
        static let appearanceMode = "de.jeskekox.Wipely.settings.appearanceMode"
        static let theme = "de.jeskekox.Wipely.settings.theme"
        static let streakFreezesAvailable = "de.jeskekox.Wipely.settings.streakFreezesAvailable"
        static let streakFrozenDays = "de.jeskekox.Wipely.settings.streakFrozenDays"
        static let longestStreakEver = "de.jeskekox.Wipely.settings.longestStreakEver"
        static let unlockedBadges = "de.jeskekox.Wipely.settings.unlockedBadges"
        static let lastAutoFreezeBatch = "de.jeskekox.Wipely.settings.lastAutoFreezeBatch"
        static let lastAutoFreezeAppliedAt = "de.jeskekox.Wipely.settings.lastAutoFreezeAppliedAt"
        static let iCloudSyncEnabled = "de.jeskekox.Wipely.settings.iCloudSyncEnabled"
        static let lastBackupSnapshotPath = "de.jeskekox.Wipely.settings.lastBackupSnapshotPath"
        static let lastBackupSnapshotAt = "de.jeskekox.Wipely.settings.lastBackupSnapshotAt"
    }
}


// MARK: - Date helpers für Streak-Persistenz

extension ISO8601DateFormatter {

    /// Einheitlich konfigurierter `DateFormatter` für „yyyy-MM-dd"-Strings:
    /// POSIX-Locale + GMT-Zeitzone, damit die Persistenz unabhängig von
    /// User-Locale und Zeitzone bleibt. Lokale Helper-Funktion, weil ein
    /// `DateFormatter` an sich schon thread-safe ist und wir die Allokation
    /// nicht teilen müssen — wichtig ist nur, dass die Konfiguration nur
    /// an EINER Stelle steht.
    private static func makeISODayFormatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }

    /// Gibt den Datums-Anteil eines `Date` als „yyyy-MM-dd"-String zurück.
    static func dayString(from date: Date) -> String {
        makeISODayFormatter().string(from: date)
    }

    /// Parst einen vom obigen Formatter erzeugten String zurück. Nil bei
    /// Format-Bruch (kommt nur bei manueller UserDefaults-Manipulation vor).
    static func day(from string: String) -> Date? {
        makeISODayFormatter().date(from: string)
    }
}


// MARK: - PreferredLanguage

/// Mögliche Sprach-Modi. `system` ist der Default und folgt den
/// macOS-Einstellungen; alle anderen erzwingen unabhängig davon.
///
/// AKTUELLER ÜBERSETZUNGS-STATUS
/// Deutsch und Englisch (als UK-Englisch) sind vollständig übersetzt.
/// Französisch, Spanisch und Italienisch haben eine übersetzte Core-
/// UX-Ebene (Menü-Items, Buttons, Hauptbuttons, Preset-Namen); längere
/// Erklärtexte fallen auf Englisch zurück. Vollständige Übersetzungen
/// kommen, wenn Native-Speaker die Strings geprüft haben.
enum PreferredLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case german
    case english   // UK-Englisch
    case french
    case spanish
    case italian

    var id: String { rawValue }

    /// Lokalisierter Anzeige-Name für den Picker.
    var displayName: String {
        switch self {
        case .system:  return String(localized: "System")
        case .german:  return String(localized: "Deutsch")
        case .english: return String(localized: "Englisch (UK)")
        case .french:  return String(localized: "Französisch")
        case .spanish: return String(localized: "Spanisch")
        case .italian: return String(localized: "Italienisch")
        }
    }

    /// `AppleLanguages`-Override-Liste. Erste Sprache in der Liste wird
    /// präferiert; die zweite ist ein Fallback für den Fall, dass die
    /// spezifische Variante nicht vorhanden ist.
    var appleLanguageOverride: [String]? {
        switch self {
        case .system:  return nil
        case .german:  return ["de"]
        case .english: return ["en-GB", "en"]  // UK bevorzugt, Fallback auf generisches EN
        case .french:  return ["fr"]
        case .spanish: return ["es"]
        case .italian: return ["it"]
        }
    }
}
