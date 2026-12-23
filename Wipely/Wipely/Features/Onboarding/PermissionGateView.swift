//
//  PermissionGateView.swift
//  Wipely › Features › Onboarding
//
//  Wird statt des Hauptfensters angezeigt, solange Wipely keine
//  Accessibility-Permission hat. Führt den User durch ein einmaliges
//  Onboarding, um die App in die macOS-Bedienungshilfen-Liste einzutragen.
//
//  WARUM NICHT AUTO-REGISTRIERUNG?
//  Wipely läuft in der App Sandbox — macOS registriert sandboxed Apps nicht
//  automatisch in der Accessibility-Liste. Der User muss einmal manuell
//  per „+" in den Systemeinstellungen unsere App hinzufügen. Einmal gemacht,
//  nie wieder nötig (bis Re-Install).
//
//  Unser UX-Pfad dafür:
//   1. Primärer Button öffnet Systemeinstellungen UND Finder mit Wipely.app
//   2. User sieht beide Fenster nebeneinander
//   3. Per „+" in Systemeinstellungen die Wipely.app aus dem Finder
//      auswählen (oder per Drag&Drop)
//   4. Haken setzen → Polling bemerkt Change → Auto-Advance
//
//  Dieser View ist M1.2-Minimal. In M3.2 (Onboarding) wird er Teil eines
//  größeren Multi-Step-Wizards.
//

import SwiftUI


struct PermissionGateView: View {
    @Environment(\.wipelyAccent) private var accent


    @Environment(AccessibilityPermissionMonitor.self) private var monitor

    var body: some View {
        VStack(alignment: .leading, spacing: WipelySpacing.l) {

            // MARK: Überschrift
            Text("Wipely braucht eine Berechtigung")
                .font(.title).fontWeight(.semibold)

            // MARK: Kurz-Erklärung
            Text("""
                Um Tastatur und Trackpad während der Reinigung kurz zu sperren, \
                braucht Wipely Zugriff auf die Bedienungshilfen. Einmal einrichten, \
                dann nie wieder.
                """)
                .font(WipelyFonts.tipText)
                .foregroundStyle(WipelyColors.warmGray)
                .fixedSize(horizontal: false, vertical: true)

            // MARK: Schritt-für-Schritt-Anleitung
            VStack(alignment: .leading, spacing: WipelySpacing.s) {
                StepRow(number: 1, text: String(localized: "Klick unten auf \"Öffnen\" — die Bedienungshilfen erscheinen, Wipely steht bereits in der Liste."))
                StepRow(number: 2, text: String(localized: "Schieb den Schalter neben Wipely auf \"An\"."))
                StepRow(number: 3, text: String(localized: "Wipely startet dann automatisch."))
            }

            // MARK: Call-to-Action
            HStack(spacing: WipelySpacing.m) {
                Button {
                    // Erzwingt den System-Prompt (registriert Wipely bei TCC,
                    // idempotent) und öffnet direkt die Bedienungshilfen.
                    monitor.requestAccess()
                    monitor.openSystemSettings()
                } label: {
                    Text("Bedienungshilfen öffnen")
                        .padding(.horizontal, WipelySpacing.m)
                        .padding(.vertical, WipelySpacing.s)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .accessibilityLabel("Bedienungshilfen öffnen, um Wipely freizuschalten")

                Text("Sobald aktiviert, geht's hier automatisch weiter.")
                    .font(WipelyFonts.tipText)
                    .foregroundStyle(WipelyColors.warmGray)
            }

            // Fallback: Drag-&-Drop-Weg, falls Wipely nicht in der Liste
            // erscheint (TCC-Cache-Problem, seltene Edge-Cases).
            Button {
                monitor.revealAppInFinder()
            } label: {
                Text("Wipely wird nicht angezeigt? Im Finder zeigen")
                    .font(.caption)
            }
            .buttonStyle(.plain)
            .foregroundStyle(accent)
            .accessibilityHint("Öffnet den Finder mit der Wipely-App, zum manuellen Hinzufügen per Plus-Button in den Systemeinstellungen.")

            Spacer()
        }
        .padding(WipelySpacing.xl)
        .frame(minWidth: 600, minHeight: 420, alignment: .topLeading)

        // Beim ersten Rendern: System-Prompt triggern, damit Wipely unter
        // macOS 13+ automatisch in der TCC-Liste erscheint. Kein Drag-
        // &-Drop nötig — der User muss nur den Schalter umlegen.
        .task {
            monitor.registerWithSystemIfNeeded()
        }
    }
}


// MARK: - Step-Zeile (private Sub-View)

/// Kleine Komponente: nummerierter Aufzählungspunkt. Private, weil sie nur
/// innerhalb der Gate-View Sinn hat.
private struct StepRow: View {
    @Environment(\.wipelyAccent) private var accent

    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: WipelySpacing.s) {
            // Nummer in Mint-Kreis — hebt den Schritt visuell hervor
            Text("\(number)")
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(accent)
                .clipShape(Circle())
                .accessibilityHidden(true)  // Nummer wird via Label-Prefix vorgelesen

            Text(text)
                .font(WipelyFonts.tipText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("Schritt \(number): \(text)")
        }
    }
}


// MARK: - Preview

#Preview("Permission fehlt") {
    let monitor = AccessibilityPermissionMonitor(
        provider: PreviewDeniedProvider(),
        pollingInterval: .seconds(60),
        autoStart: false
    )
    PermissionGateView()
        .environment(monitor)
}

private struct PreviewDeniedProvider: AccessibilityPermissionProviding {
    func isGranted() -> Bool { false }
    func requestAccess() {}
    func openSystemSettings() {}
    func revealAppInFinder() {}
}
