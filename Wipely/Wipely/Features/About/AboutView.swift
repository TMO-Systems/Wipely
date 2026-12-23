//
//  AboutView.swift
//  Wipely › Features › About
//
//  Custom-About-Dialog, der den macOS-Standard-Panel ersetzt. Zeigt das
//  Wipely-Logo, den Marken-Namen, die aktuelle Version + Build-Nummer,
//  den Hersteller-Credit („TMO Systems") und einen klickbaren Link zur
//  Website.
//
//  WIE WIR DAS ANSTATT DES SYSTEM-ABOUT-PANELS ZEIGEN
//  In `WipelyApp` ersetzen wir die `CommandGroup(replacing: .appInfo)`-
//  Gruppe durch einen eigenen Menüpunkt, der diesen View in einem
//  eigenen Window öffnet. Dadurch bleibt das Menüpunkt-Verhalten
//  macOS-konform (unter dem App-Namen, mit ⌘-Keyboard-Shortcut), aber
//  das Fenster ist unseres.
//
//  WARUM CUSTOM STATT `NSApp.orderFrontStandardAboutPanel`?
//  Das Standard-Panel akzeptiert zwar Override-Keys (z.B.
//  `ApplicationName`, `Credits`), aber kein Custom-Logo als SwiftUI-View.
//  Unser Logo ist eine vektorgrafische `WipelyLogo`-Komponente — das
//  sollen wir auch hier zeigen, nicht als statisches PNG einfrieren.
//

import SwiftUI
import AppKit


struct AboutView: View {
    @Environment(\.wipelyAccent) private var accent


    var body: some View {
        VStack(spacing: WipelySpacing.l) {
            WipelyLogo(size: 128)
                .accessibilityLabel("Wipely-Logo")

            VStack(spacing: WipelySpacing.s) {
                Text("Wipely")
                    .font(.largeTitle).fontWeight(.semibold)

                Text(versionString)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Text("Bewusst Reinigen für dein MacBook.")
                .font(WipelyFonts.tipText)
                .foregroundStyle(WipelyColors.warmGray)
                .multilineTextAlignment(.center)

            Divider()
                .padding(.horizontal, WipelySpacing.xl)

            VStack(spacing: WipelySpacing.s) {
                Text("Entwickelt von")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text("TMO Systems")
                    .font(.headline)

                Link("tmo-systems.de", destination: URL(string: "https://tmo-systems.de")!)
                    .font(.callout)
                    .foregroundStyle(accent)
            }

            Text(copyrightString)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .padding(.top, WipelySpacing.s)
        }
        .padding(WipelySpacing.xl)
        .frame(width: 360, height: 460)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Über Wipely. \(versionString). Entwickelt von TMO Systems.")
    }


    // MARK: - Version-Lookup

    /// Liest `CFBundleShortVersionString` + `CFBundleVersion` aus der
    /// laufenden Bundle. Fallback auf „dev", wenn Xcode einen Preview-
    /// Build ohne Bundle serviert.
    private var versionString: String {
        let info = Bundle.main.infoDictionary
        let marketing = info?["CFBundleShortVersionString"] as? String ?? "dev"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "Version \(marketing) (\(build))"
    }

    /// Dynamisches Copyright-Jahr basierend auf der System-Zeit.
    private var copyrightString: String {
        let year = Calendar.current.component(.year, from: Date())
        return "© \(year) TMO Systems · Freie Software (GPL-3.0)"
    }
}


// MARK: - Window-Öffnen (AppKit-Bridge)

/// Erzeugt-oder-hebt-vor ein einzelnes About-Window. Wird aus dem
/// Wipely-Menü aufgerufen.
@MainActor
enum AboutWindowController {

    /// Wir behalten die Referenz hier, damit wiederholte Klicks auf
    /// „Über Wipely" dasselbe Fenster reaktivieren statt ein zweites
    /// zu öffnen.
    private static var window: NSWindow?

    static func showOrActivate() {
        if let existing = window {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let hosting = NSHostingController(rootView: AboutView())
        let newWindow = NSWindow(contentViewController: hosting)
        newWindow.title = String(localized: "Über Wipely")
        newWindow.styleMask = [.titled, .closable]
        newWindow.isReleasedWhenClosed = false
        newWindow.center()
        newWindow.setFrameAutosaveName("WipelyAboutWindow")

        NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: newWindow,
            queue: .main
        ) { _ in
            // Fenster-Referenz aufräumen, damit das nächste Öffnen
            // frisch rendert.
            Task { @MainActor in
                window = nil
            }
        }

        window = newWindow
        newWindow.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}


// MARK: - Preview

#Preview("Über Wipely") {
    AboutView()
}
