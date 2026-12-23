//
//  AppRelaunch.swift
//  Wipely › Core › Settings
//
//  Kleiner Helfer, der Wipely sauber neu startet. Wird z.B. nach einem
//  Sprachwechsel aus den Einstellungen heraus aufgerufen — Apple's
//  Bundle-Resource-Loader liest `AppleLanguages` nur einmal beim Launch,
//  daher muss der Prozess neu hochfahren, damit Strings in der gewählten
//  Sprache gerendert werden.
//
//  WIE
//  Wir starten die gleiche `.app` per `NSWorkspace.openApplication(...)`
//  in einer neuen Instanz und terminieren direkt danach den laufenden
//  Prozess. `NSWorkspace` ist App-Sandbox-konform — anders als ein
//  direkter `Process()`-Aufruf auf `/usr/bin/open`, der unter Sandbox
//  blockiert würde.
//
//  Rückfall: schlägt der Launch fehl, beenden wir trotzdem — der User
//  kann dann manuell aus Dock/Spotlight neu starten.
//

import AppKit
import os


@MainActor
enum AppRelaunch {

    /// Beendet die aktuelle Wipely-Instanz und startet dieselbe `.app` in
    /// einer neuen Instanz. Non-blocking — die Methode kehrt sofort
    /// zurück, der eigentliche Terminate passiert im Completion-Handler
    /// des Launch-Requests.
    static func relaunch() {
        let bundleURL = Bundle.main.bundleURL
        WipelyLogger.app.info("AppRelaunch: triggering relaunch via NSWorkspace")

        let config = NSWorkspace.OpenConfiguration()
        // Ohne dieses Flag würde LaunchServices erkennen, dass bereits
        // eine Instanz von Wipely läuft, und einfach das bestehende
        // Fenster aktivieren — statt eine neue Instanz zu starten.
        config.createsNewApplicationInstance = true
        // `activates` sorgt dafür, dass die neue Instanz sofort in den
        // Vordergrund kommt (keinen stillen Background-Launch).
        config.activates = true

        NSWorkspace.shared.openApplication(at: bundleURL, configuration: config) { _, error in
            // `openApplication` ruft den Completion-Handler ggf. auf
            // einer Background-Queue auf. Terminate muss auf Main.
            DispatchQueue.main.async {
                if let error {
                    WipelyLogger.app.error(
                        "AppRelaunch: Neue Instanz konnte nicht gestartet werden: \(String(describing: error), privacy: .public) — beende trotzdem"
                    )
                }
                NSApp.terminate(nil)
            }
        }
    }
}
