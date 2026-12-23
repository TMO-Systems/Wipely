//
//  LiquidGlassOverlayView.swift
//  Wipely › Features › Cleaning › Overlay
//
//  SwiftUI-Content, der im Vollbild-Overlay während der Reinigung gezeigt
//  wird. Großer Mint-Countdown in der Mitte, Material-Blur als Hintergrund
//  (unter macOS 26 automatisch als Liquid-Glass gerendert).
//
//  ACCESSIBILITY
//  - @Environment(\.accessibilityReduceMotion): aktuell keine Animationen
//    zu reduzieren, Haken schon gesetzt für spätere Erweiterungen
//  - @Environment(\.accessibilityReduceTransparency): Material wechselt
//    automatisch zu solid, wenn der User das aktiviert hat
//  - Der Countdown ist klein genug für VoiceOver — Label per
//    .accessibilityLabel formuliert wie ein Satz, nicht nur die Zahl
//

import SwiftUI


struct LiquidGlassOverlayView: View {

    /// Der ViewModel, dessen `remainingSeconds` wir zeigen. @Observable
    /// macht die Property-Reads reaktiv — der View rendert bei jedem Tick neu.
    let viewModel: QuickCleanViewModel

    // AppSettings für conditional Unlock-Hinweise
    @Environment(AppSettings.self) private var appSettings

    // Accessibility-Environment
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// Theme-Accent für den Countdown-Text.
    @Environment(\.wipelyAccent) private var accent

    /// Timer-Font-Größe, gekoppelt an Dynamic Type. Im Low-Vision-Modus
    /// (AX5) wächst der Countdown automatisch mit.
    @ScaledMetric(relativeTo: .largeTitle) private var timerSize: CGFloat = WipelyFonts.timerBaseSize

    var body: some View {
        ZStack {
            // MARK: Hintergrund (M3.7 Material-Upgrade)
            //
            // Seit M3.7 nutzen wir ein SwiftUI-`Material` als Hintergrund.
            // Auf macOS 26 rendert das System das automatisch als Liquid
            // Glass (echter Desktop-Blur), auf älteren Versionen als
            // dezenten Dark-Blur. Der Mint-Countdown + Unlock-Hints heben
            // sich durch die leicht entsättigte Transluzenz besonders
            // gut ab.
            //
            // Reduce-Transparency-Fallback: System-UI schaltet Material
            // automatisch auf solide Flächen um (Apple-Handhabung). Wir
            // ergänzen zusätzlich eine solide Fallback-Schicht, damit der
            // Kontrast AA sicher erreicht — auf Gast-Configs mit starken
            // Kontrast-Einstellungen sieht der User dann einen fast
            // schwarzen Untergrund mit Mint-Text (Kontrastverhältnis > 7:1,
            // AAA-tauglich für den zentralen Timer).
            ZStack {
                if reduceTransparency {
                    Color.black.opacity(0.98)
                } else {
                    Rectangle().fill(.ultraThinMaterial)
                    Color.black.opacity(0.55)  // Dimmer-Overlay für
                                               // Kontrast zum Mint-Timer
                }
            }
            .ignoresSafeArea()

            // MARK: Countdown mittig (konsistent, egal welche Settings)
            VStack(spacing: WipelySpacing.m) {

                Spacer()

                Text("\(viewModel.remainingSeconds)")
                    .font(.system(size: timerSize, weight: .light, design: .monospaced))
                    .foregroundStyle(accent)
                    .monospacedDigit()  // feste Ziffernbreite, kein Wackeln
                    .accessibilityLabel("Noch \(viewModel.remainingSeconds) Sekunden")
                    .accessibilityAddTraits(.updatesFrequently)

                Text("Reinigung läuft")
                    .font(WipelyFonts.phaseLabel)
                    .foregroundStyle(.white.opacity(0.85))
                    .accessibilityHidden(true)  // Information ist in Hauptlabel enthalten

                Spacer()  // Puffer nach unten

                // Unlock-Hinweise — nur für aktivierte Methoden, damit der
                // User nicht ins Leere klickt/tippt.
                VStack(spacing: WipelySpacing.s) {
                    if appSettings.chargerCycleEnabled {
                        Label(
                            "Ladekabel kurz ab- und wieder anstecken",
                            systemImage: "cable.connector"
                        )
                    }
                }
                .font(WipelyFonts.tipText)
                .foregroundStyle(.white.opacity(0.65))
                .padding(.bottom, WipelySpacing.xl)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(unlockHintsAccessibilityLabel)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }


    // MARK: - Private Computed

    /// Accessibility-Label für den Unlock-Hinweis-Block.
    private var unlockHintsAccessibilityLabel: String {
        if appSettings.chargerCycleEnabled {
            return "Zum vorzeitigen Beenden: Ladekabel kurz abziehen und wieder einstecken"
        } else {
            return ""  // keine Unlock-Methoden angeboten, nur Timer
        }
    }
}


// MARK: - Preview

#Preview("Countdown aktiv") {
    // Preview-ViewModel mit "laufendem" State
    let viewModel = QuickCleanViewModel()
    viewModel.start(duration: 60, onFinished: {})
    return LiquidGlassOverlayView(viewModel: viewModel)
        .frame(width: 800, height: 500)
        .environment(AppSettings())
}
