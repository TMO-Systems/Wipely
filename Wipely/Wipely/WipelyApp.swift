//
//  WipelyApp.swift
//  Wipely
//
//  Created 2026-04 by TMO Systems · tmo-systems.de
//

import SwiftUI
import SwiftData
// `os` ist Apples unified Logging-Framework. Muss in JEDER Datei importiert
// werden, die Logger.info(...)/.error(...) etc. aufruft.
import os
// AppKit für NSAlert (pre-Window-Dialog bei Geräte-Abbruch in init()).
import AppKit


@main
struct WipelyApp: App {

    @State private var permissionMonitor = AccessibilityPermissionMonitor()
    @State private var appSettings = AppSettings()

    /// Shared MainWindowViewModel — liegt hier statt in MainWindowView,
    /// damit das Menüleisten-Icon (eine separate Scene) dasselbe
    /// Cleaning-Dispatch-Objekt nutzen kann wie das Hauptfenster. Ohne
    /// diese Hebung könnte ein Menu-Bar-Klick keine Reinigung auslösen,
    /// weil er keinen Zugang zum ViewModel hätte.
    @State private var mainWindowViewModel = MainWindowViewModel()

    /// Sparkle-basierter Auto-Updater für den Direct-Distribution-Flow.
    /// Nur in Release wirksam (dort ist SUFeedURL + SUPublicEDKey via
    /// `plutil`-Patch im `release.sh` in die Info.plist gesetzt). In
    /// Debug-Builds loggt Sparkle „no feed URL" und tut sonst nichts.
    @State private var updater = WipelyUpdater()

    /// Badge-Unlock-Notifier — durchgereicht ins Environment, damit
    /// MainWindowView die Toasts rendert und MainWindowViewModel sie
    /// nach erfolgreichen Reinigungen befüllt.
    @State private var badgeNotifier = BadgeUnlockNotifier()

    init() {
        WipelyLogger.app.info("Wipely gestartet")

        // Reste der früheren Lizenz-Freischaltung (bis Build 6) entfernen.
        LegacyLicenseCleanup.run()

        // Defensiv: iCloud-Sync-Feature ist in dieser Build-Version
        // deaktiviert (Entitlements + UI raus). Falls der User in einer
        // früheren Version den Toggle auf true gesetzt hatte, würde er
        // jetzt in UserDefaults stehen und keinen sichtbaren Effekt haben
        // (kein UI, kein CloudKit). Wir setzen ihn explizit zurück, um
        // jeden Rest-Zustand sauber zu halten — schützt zusätzlich davor,
        // dass künftige Re-Aktivierung versehentlich auf einem alten,
        // krummen Stand aufsetzt.
        let key = "de.jeskekox.Wipely.settings.iCloudSyncEnabled"
        if UserDefaults.standard.bool(forKey: key) {
            UserDefaults.standard.set(false, forKey: key)
            WipelyLogger.app.notice("iCloud-Sync-Toggle automatisch deaktiviert (Feature vorübergehend nicht verfügbar)")
        }

        // Crash-Recovery: falls ein vorheriger Lauf mit aktivem
        // Display-Dim gecrasht ist, räumen wir die Gamma-Kurve hier
        // einmal auf. Idempotent, kostet nichts im Normalfall.
        DisplayDimmerSafety.restoreOnLaunch()

        guard DeviceChecker.isMacBook() else {
            WipelyLogger.app.error("Kein MacBook erkannt — App beendet sich.")
            presentNotMacBookAlertAndQuit()
        }

        WipelyLogger.app.info("MacBook erkannt — Start normal.")
    }

    /// SwiftData-Container. Registriert das `CleaningSession`-Schema und
    /// versucht, die DB aus dem App-Container zu laden. Falls das scheitert
    /// (z.B. Schema-Migration unmöglich nach Model-Änderung), fällt der
    /// Code defensiv auf eine In-Memory-Variante zurück, damit die App
    /// startbar bleibt. Sessions gehen dann verloren, aber die App crasht
    /// nicht — viel besser als fatalError.
    ///
    /// **Kein CloudKit-Mirroring (Hotfix 1.0.4 nach P0-Crash-Report 2026-05-23)**
    ///
    /// User-Crash auf macOS 26.3.1 (MacBookPro18,2):
    /// `NSCloudKitMirroringDelegate` initialisiert sich beim App-Start,
    /// obwohl alle iCloud-Entitlements aus dem Bundle entfernt sind.
    ///
    /// Vermutete Ursache: legacy CloudKit-Metadata im SQLite-Store von
    /// einem früheren Build, der noch Entitlements hatte → CoreData
    /// erkennt beim Store-Open „dieser Store war mal CloudKit-fähig" und
    /// versucht das Setup zu wiederholen → SIGTRAP, weil ohne
    /// Entitlements keine Container-Identität ermittelbar.
    ///
    /// Drei-Schicht-Verteidigung:
    /// 1. `cloudKitDatabase: .none` explizit (Default-Param hat sich
    ///    historisch nicht zuverlässig verhalten — explizit ist sicherer)
    /// 2. **Store-Sanitization** vor Container-Open: wenn die SQLite-
    ///    Sidecar-Files (`-shm`, `-wal`, `ckAssetFiles/`) auf eine alte
    ///    CloudKit-Konfiguration hindeuten, neutralisieren wir sie
    ///    (siehe `CloudKitMetadataCleaner` unten).
    /// 3. Hardened-Runtime entfernt CloudKit-Entitlement auch zur
    ///    Laufzeit, nicht nur signing-time.
    var sharedModelContainer: ModelContainer = {
        let schema = Schema(versionedSchema: WipelySchemaV1.self)

        // HOTFIX 1.0.4: Falls der Store von einer früheren Wipely-Version
        // CloudKit-Metadata enthält → wegmachen, BEVOR SwiftData den
        // ModelContainer öffnet. Best-effort: failt es, fahren wir
        // trotzdem fort, werden aber unten beim ModelContainer-Init
        // mit dem alten Crash bestraft. Im worst-case fängt das `catch`
        // unten + In-Memory-Fallback.
        CloudKitMetadataCleaner.sanitizeIfNeeded()

        do {
            let config = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: false,
                // EXPLIZIT — Default kann SwiftData auf macOS 26.3+ falsch
                // interpretieren (siehe Crash-Report 2026-05-23).
                cloudKitDatabase: .none
            )
            WipelyLogger.persistence.info("ModelContainer initialisiert (lokal-only)")
            return try ModelContainer(
                for: schema,
                migrationPlan: WipelyMigrationPlan.self,
                configurations: config
            )
        } catch {
            WipelyLogger.persistence.error(
                "Persistent ModelContainer fehlgeschlagen, Fallback auf In-Memory: \(error.localizedDescription, privacy: .public)"
            )
            let config = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: true,
                cloudKitDatabase: .none
            )
            // Letzte Verteidigungslinie: in-memory ModelContainer. Wenn DAS
            // auch fehlschlägt, kann die App fundamental nicht laufen
            // (kein Schema, kein Datenmodell). `fatalError` mit klarem
            // Hinweis ist hier ehrlicher als `try!` — wir wollen, dass
            // das Crash-Log sofort verständlich ist.
            do {
                return try ModelContainer(
                    for: schema,
                    migrationPlan: WipelyMigrationPlan.self,
                    configurations: config
                )
            } catch let fatal {
                fatalError(
                    "Wipely konnte weder einen persistenten noch einen In-Memory-ModelContainer initialisieren. " +
                    "Persistent-Fehler: \(error.localizedDescription). " +
                    "In-Memory-Fehler: \(fatal.localizedDescription). " +
                    "Das deutet auf ein Schema-Bug oder eine Migration hin, die nicht durchläuft."
                )
            }
        }
    }()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(permissionMonitor)
                .environment(appSettings)
                .environment(mainWindowViewModel)
                .environment(badgeNotifier)
                .wipelyAppearance(appSettings.appearanceMode)
                .wipelyTheme(appSettings.theme)
        }
        .modelContainer(sharedModelContainer)
        .commands {
            // Standard-„Über Wipely"-Menüpunkt (im App-Menü, ganz oben)
            // wird durch unseren eigenen Dialog ersetzt. Der Titel
            // bleibt macOS-konform, damit Muscle-Memory + VoiceOver-
            // Menüstruktur nicht überrascht werden.
            CommandGroup(replacing: .appInfo) {
                Button("Über Wipely") {
                    AboutWindowController.showOrActivate()
                }
            }

            // Direkt unter „Über Wipely" landet der Sparkle-Menüpunkt
            // „Nach Updates suchen…". macOS-Nutzer:innen erwarten
            // Update-Checks genau an dieser Stelle (analog zu Safari,
            // Xcode, Transmission etc.). Der Button disabled sich
            // automatisch, solange ein Check bereits läuft.
            CommandGroup(after: .appInfo) {
                CheckForUpdatesView(updater: updater.updater)
            }

            // Statistik-Fenster aus dem View-Menü öffnen. Standard-macOS-
            // Pattern: View-bezogene Befehle gehen unter `.windowList`.
            CommandGroup(after: .windowList) {
                Divider()
                StatisticsMenuItem()
            }

            // Hilfe-Menü durch unsere eigenen Einträge ersetzen.
            HelpCommands()
        }

        // macOS-Standard-Settings-Scene — automatisch per ⌘, erreichbar
        // und als Menüpunkt "Einstellungen…" im Wipely-Menü.
        // `modelContainer` explizit AUF DER VIEW (nicht auf der Scene)
        // setzen, weil SwiftData sonst unter Umständen die @Query evaluiert,
        // bevor der Scene-Modifier greift — das hat in unseren Logs die
        // Warning "Set a .modelContext in view's environment to use Query"
        // ausgelöst.
        Settings {
            SettingsView(settings: appSettings)
                .modelContainer(sharedModelContainer)
                .wipelyAppearance(appSettings.appearanceMode)
                .wipelyTheme(appSettings.theme)
        }

        // Statistik-Fenster — separate Scene, damit der User parallel zum
        // Hauptfenster seine Stats sehen kann. `id: "statistics"` erlaubt
        // das gezielte Öffnen via `openWindow(id:)` aus dem Streak-Pill
        // im Hauptfenster und aus dem Help-Menü.
        Window(String(localized: "Statistiken"), id: "statistics") {
            StatisticsView()
                .modelContainer(sharedModelContainer)
                .environment(appSettings)
                .wipelyAppearance(appSettings.appearanceMode)
                .wipelyTheme(appSettings.theme)
        }
        .windowResizability(.contentSize)

        // Menüleisten-Icon (optional, per Settings ein-/ausschaltbar).
        // Mit Autostart kombiniert ist das der bequeme Weg, Wipely im
        // Hintergrund zu lassen und trotzdem 1-Klick-Zugriff zu haben.
        // `isInserted` bindet direkt an die Setting — schaltet das Icon
        // live in/aus der Menüleiste, ohne App-Neustart.
        MenuBarExtra(
            "Wipely",
            systemImage: "sparkles",
            isInserted: Binding(
                get: { appSettings.menuBarExtraEnabled },
                set: { appSettings.menuBarExtraEnabled = $0 }
            )
        ) {
            MenuBarContentView()
                .modelContainer(sharedModelContainer)
                .environment(appSettings)
                .environment(mainWindowViewModel)
                .wipelyAppearance(appSettings.appearanceMode)
                .wipelyTheme(appSettings.theme)
        }
    }
}


// MARK: - Statistics-Menüpunkt

/// Kleiner Helfer, damit wir `@Environment(\.openWindow)` benutzen können
/// — das geht nur in einer View, nicht direkt in einer `CommandGroup`.
/// Liefert einen Button mit ⌘⇧S als Shortcut, der das Statistik-Fenster
/// in den Vordergrund holt (oder neu öffnet, falls es geschlossen ist).
private struct StatisticsMenuItem: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button(String(localized: "Statistiken anzeigen…")) {
            openWindow(id: "statistics")
        }
        .keyboardShortcut("s", modifiers: [.command, .shift])
    }
}


// MARK: - Menu-Bar-Inhalt

/// Dropdown-Inhalt des Menüleisten-Icons. Bietet:
///   - Hauptfenster in den Vordergrund holen (⌘O)
///   - Direktstart für die beiden Built-In-Presets
///   - Beenden (⌘Q)
///
/// Für die Preset-Start-Buttons nutzen wir den app-weit geteilten
/// `MainWindowViewModel` aus dem Environment (wird in WipelyApp erzeugt
/// und an alle Scenes verteilt). Vor dem Start holen wir das Hauptfenster
/// in den Vordergrund — sonst greift `enterFullscreen` ins Leere, weil
/// es `NSApp.keyWindow` erwartet.
private struct MenuBarContentView: View {

    @Environment(MainWindowViewModel.self) private var viewModel
    @Environment(\.modelContext) private var modelContext

    /// Built-In-Presets für den Direktstart aus dem Menü.
    @Query(
        filter: #Predicate<UserPreset> { $0.isBuiltIn == true },
        sort: \UserPreset.sortOrder
    ) private var builtInPresets: [UserPreset]

    var body: some View {
        Button("Wipely öffnen") {
            bringMainWindowToFront()
        }
        .keyboardShortcut("o", modifiers: [.command])

        Divider()

        // Direkt-Start für Built-In-Presets (Schnellreinigung,
        // Rundum-Pflege). Namen kommen live aus SwiftData, damit
        // User-Änderungen an den Built-Ins (Reset-To-Default,
        // Name-Edit) auch im Menü sichtbar sind.
        ForEach(builtInPresets) { preset in
            Button(preset.name) {
                startPreset(preset)
            }
        }

        Divider()

        Button("Beenden") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q", modifiers: [.command])
    }


    // MARK: - Actions

    /// App aktivieren + Hauptfenster in den Fokus bringen. Falls die App
    /// im Hintergrund war, erscheint sie jetzt oben.
    private func bringMainWindowToFront() {
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: { !$0.isVisible || $0.isMiniaturized }) {
            window.deminiaturize(nil)
            window.makeKeyAndOrderFront(nil)
        } else if let main = NSApp.windows.first {
            main.makeKeyAndOrderFront(nil)
        }
    }

    /// Bringt das Fenster in den Vordergrund und startet den Preset
    /// unmittelbar. Kleine Mini-Verzögerung, weil `enterFullscreen`
    /// im ViewModel `NSApp.keyWindow` liest — das braucht den Fokus-
    /// Wechsel einen Moment, sonst passiert der Fullscreen im alten
    /// Window-State.
    private func startPreset(_ preset: UserPreset) {
        bringMainWindowToFront()
        viewModel.selectedPreset = preset
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            viewModel.runPreset(preset)
        }
    }
}


// MARK: - Root-Router

/// Routet zwischen Onboarding-Wizard, Permission-Gate und Hauptfenster.
///
/// Reihenfolge:
///   1. Onboarding noch nicht durchlaufen → `OnboardingView` (das kümmert
///      sich intern um die Permission-Anforderung als Teil des Wizards).
///   2. Onboarding durch, aber Permission nachträglich entzogen → Fallback
///      auf den schlanken `PermissionGateView`.
///   3. Alles gut → `MainWindowView`.
struct RootView: View {

    @Environment(AccessibilityPermissionMonitor.self) private var monitor
    @Environment(AppSettings.self) private var settings

    var body: some View {
        // Debug-Log hilft zu sehen, welcher Routing-Ast gezogen wird.
        // Wenn hier trotz durchlaufenen Onboarding "Onboarding" steht,
        // dann ist die Persistenz kaputt. Wenn "MainWindow", aber der
        // User sieht Onboarding, läuft eine andere Scene drüber.
        let _ = WipelyLogger.ui.info(
            "RootView routing: onboarding=\(settings.hasCompletedOnboarding, privacy: .public), granted=\(monitor.isGranted, privacy: .public)"
        )

        if !settings.hasCompletedOnboarding {
            OnboardingView()
        } else if monitor.isGranted {
            MainWindowView()
        } else {
            PermissionGateView()
        }
    }
}


// MARK: - Helper-Funktionen (file-privat)

@MainActor
private func presentNotMacBookAlertAndQuit() -> Never {
    let alert = NSAlert()
    alert.messageText = String(localized: "Wipely ist für MacBooks gemacht")
    alert.informativeText = String(localized: """
        Wipely hilft beim Reinigen von Tastatur, Trackpad und Display \
        von MacBooks, indem diese Eingabegeräte temporär gesperrt werden.

        Auf Desktop-Macs (Mac mini, iMac, Mac Studio, Mac Pro) ergibt das \
        keinen Sinn — einfach Tastatur und Maus abziehen zum Reinigen.
        """)
    alert.alertStyle = .informational
    alert.addButton(withTitle: String(localized: "Schließen"))
    alert.runModal()

    exit(0)
}
