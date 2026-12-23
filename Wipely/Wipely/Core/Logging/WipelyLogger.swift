//
//  WipelyLogger.swift
//  Wipely › Core › Logging
//
//  Zentrale Logger-Instanzen für alle Wipely-Subsysteme.
//
//  Apple's `Logger` (aus `os.log` / Framework `os`) ist das moderne Unified-
//  Logging-API und ersetzt `NSLog()`, `print()` und das alte `os_log` C-Makro.
//
//  Vorteile gegenüber `print()`:
//    - Logs gehen in die System-Log-Datenbank → sichtbar in Console.app
//      und Xcode's Debug-Konsole, nicht nur lokal auf stdout
//    - Null Performance-Kosten, wenn das Log-Level inaktiv ist (Debug-Logs
//      werden in Release-Builds statisch weg-optimiert, wenn so konfiguriert)
//    - Automatic Privacy Redaction: sensible Strings per Marker ausblendbar
//    - Filterbar nach Subsystem UND Category → zwei Dimensionen
//
//  Unser Subsystem: `de.jeskekox.Wipely` (analog zur Bundle-ID, damit
//  Log-Identität und App-Identität nicht auseinanderdriften).
//
//  Nutzung aus anderen Dateien:
//      WipelyLogger.ui.info("Start-Button gedrückt")
//      WipelyLogger.input.error("CGEventTap-Erzeugung fehlgeschlagen: \(error.localizedDescription, privacy: .public)")
//      WipelyLogger.auth.notice("Accessibility-Permission erteilt")
//
//  WICHTIG: Jeder interpolierte Wert MUSS eine explizite
//  `privacy:`-Annotation tragen (`.public` oder `.private`). Sonst
//  läuft das in einer macOS-Version mal mit Klartext, in einer anderen
//  mit `<private>` — Information-Disclosure-Risiko. CI-Lint:
//  `scripts/checks/check-logging-privacy.sh`.
//
//  Während der Entwicklung: Logs erscheinen automatisch in Xcode's
//  Debug-Konsole (unten). Im Alltag/Release: Console.app öffnen, Filter
//  `subsystem:de.jeskekox.Wipely` setzen.
//
//  Log-Level (in aufsteigender Dringlichkeit):
//    .debug   — Entwickler-Detail, nur in Debug-Builds sichtbar
//    .info    — normale Info, Standard für Lifecycle-Events
//    .notice  — leichte Beachtung, bleibt in Persistent-Logs
//    .warning — etwas ist unerwartet, aber nicht fatal
//    .error   — Fehler, der aber die App nicht abstürzen lässt
//    .fault   — schwerer System-/Programmierfehler (selten)
//

import Foundation
import os

nonisolated enum WipelyLogger {

    /// Subsystem-Identifier — alle Wipely-Logs stehen darunter.
    /// Wert = Release-Bundle-ID, damit Console.app-Filter und App-Identität
    /// konsistent bleiben. Private static: nicht von außen einsehbar.
    private static let subsystem = "de.jeskekox.Wipely"

    /// Allgemeiner App-Lifecycle (Launch, Quit, Zustandswechsel).
    static let app = Logger(subsystem: subsystem, category: "App")

    /// UI-Ebene: View-Erscheinungen, Button-Events, Screen-Übergänge.
    static let ui = Logger(subsystem: subsystem, category: "UI")

    /// CGEventTap, Keyboard- und Mouse-Blocking (siehe Core/InputBlocker).
    static let input = Logger(subsystem: subsystem, category: "Input")

    /// Power-Source-Monitoring — Ladekabel-Zyklus als Unlock (siehe M2.3).
    static let power = Logger(subsystem: subsystem, category: "Power")

    /// SwiftData und andere Persistenz-Operationen.
    static let persistence = Logger(subsystem: subsystem, category: "Persistence")

    /// Accessibility-Permission und andere Berechtigungs-bezogene Events.
    static let auth = Logger(subsystem: subsystem, category: "Auth")
}
