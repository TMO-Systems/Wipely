//
//  HelpCommands.swift
//  Wipely › Features › Help
//
//  Ersetzt das macOS-Standard-Hilfe-Menü durch unseren eigenen Satz
//  Menüpunkte. Der erste Eintrag behält den Namen „Wipely Hilfe", den
//  macOS ohnehin erwartet (Cmd-? ist systemweit an diesen Eintrag
//  gebunden).
//
//  WARUM CommandGroup statt MainMenu-NIB?
//  SwiftUI macht das Menü-Tooling inzwischen komplett deklarativ. Wir
//  hängen eine `CommandGroup(replacing: .help)` in die App-Scene ein —
//  macOS sorgt dafür, dass die Einträge unter dem richtigen Top-Level-
//  Menü landen und VoiceOver sie korrekt vorliest.
//

import SwiftUI
import AppKit


struct HelpCommands: Commands {

    var body: some Commands {
        CommandGroup(replacing: .help) {
            Button("Wipely Hilfe") {
                HelpActions.openHelp()
            }
            .keyboardShortcut("?", modifiers: [.command])

            Button("Feedback senden") {
                HelpActions.sendFeedback()
            }

            Divider()

            Button("Website öffnen") {
                HelpActions.openWebsite()
            }

            #if DEBUG
            Divider()

            Button("Logs in Console öffnen (Debug)") {
                HelpActions.openLogsInConsole()
            }

            Button("Manuelle Test-Checkliste öffnen (Debug)") {
                HelpActions.openManualChecklist()
            }
            #endif
        }
    }
}


// MARK: - Actions

/// Die Menüpunkte leiten an diese Action-Funktionen. Ausgelagert, damit
/// wir sie auch von anderer Stelle (z.B. Settings-Footer-Button, About-
/// Dialog-Link) aufrufen könnten, ohne die Menü-Struktur zu duplizieren.
@MainActor
enum HelpActions {

    /// Standard-URLs. Wenn sich die Domain oder Subroutes ändern, hier
    /// zentral anpassen — sonst nichts im Code umbauen.
    private enum Endpoints {
        static let helpURL = URL(string: "https://tmo-systems.de/wipely")!
        static let websiteURL = URL(string: "https://tmo-systems.de")!
        static let feedbackEmail = "wipely@tmo-systems.de"
    }

    static func openHelp() {
        NSWorkspace.shared.open(Endpoints.helpURL)
    }

    static func openWebsite() {
        NSWorkspace.shared.open(Endpoints.websiteURL)
    }

    /// Öffnet den Mail-Client mit vorgefertigtem Subject + Body. Wir
    /// packen die App-Version rein, damit du bei Feedback sofort siehst,
    /// woher der Bug kommt.
    static func sendFeedback() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString

        let subject = "Wipely Feedback (v\(version) · Build \(build))"
        let body = """


        ---
        Version: \(version) (\(build))
        macOS: \(osVersion)
        """

        guard
            let subjectEnc = subject.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
            let bodyEnc = body.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
            let url = URL(string: "mailto:\(Endpoints.feedbackEmail)?subject=\(subjectEnc)&body=\(bodyEnc)")
        else {
            return
        }

        NSWorkspace.shared.open(url)
    }

    #if DEBUG

    /// Öffnet Console.app und filtert direkt auf unseren Subsystem-Namen.
    /// Console.app respektiert URL-Schemes nur teilweise — wir öffnen die
    /// App und zeigen einen Hinweis, falls der Filter nicht automatisch
    /// gesetzt wird.
    static func openLogsInConsole() {
        // Console.app kann das eigene URL-Scheme `x-log-stream-source://`
        // nicht zuverlässig über NSWorkspace empfangen; wir öffnen sie
        // einfach und der User filtert selbst nach `subsystem:de.jeskekox.Wipely`.
        let consoleURL = URL(fileURLWithPath: "/System/Applications/Utilities/Console.app")
        NSWorkspace.shared.open(consoleURL)

        // Clipboard-Komfort: Filter-String ist einen Paste entfernt.
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("subsystem:de.jeskekox.Wipely", forType: .string)
    }

    /// Öffnet die Manual-Test-Checkliste aus `tests/manual/` im Standard-
    /// Markdown-Viewer (typischerweise Xcode oder ein Markdown-Editor).
    /// Pfad wird via `#filePath` aus dem Repo-Root abgeleitet.
    static func openManualChecklist() {
        let thisFile = URL(fileURLWithPath: #filePath)
        // .../Features/Help/HelpCommands.swift
        // → .../Wipely (Repo-Root ist 4 Level oben: Help, Features, Wipely, Wipely)
        let repoRoot = thisFile
            .deletingLastPathComponent()   // Help
            .deletingLastPathComponent()   // Features
            .deletingLastPathComponent()   // Wipely (Module)
            .deletingLastPathComponent()   // Wipely (Target-Wrapper)
            .deletingLastPathComponent()   // Repo-Root

        let checklistURL = repoRoot
            .appendingPathComponent("tests", isDirectory: true)
            .appendingPathComponent("manual", isDirectory: true)
            .appendingPathComponent("M3-phase3-beta.md")

        if FileManager.default.fileExists(atPath: checklistURL.path) {
            NSWorkspace.shared.open(checklistURL)
        }
    }

    #endif
}
