//
//  InfiniteCleanOverlayView.swift
//  Wipely › Features › InfiniteMode
//
//  Overlay für den Unendlichkeits-Modus. Kein Countdown — stattdessen ein
//  ruhiger „Läuft seit"-Timer + der klare Hinweis, dass nur der Ladekabel-
//  Zyklus die Sperre auflöst. Visuell identisch zu LiquidGlassOverlayView
//  (Material-Blur + Dimmer), aber mit anderem Text-Layout.
//

import SwiftUI


struct InfiniteCleanOverlayView: View {

    let viewModel: InfiniteCleanViewModel

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.wipelyAccent) private var accent

    /// Timer-Font-Größe, gekoppelt an Dynamic Type (Low-Vision-Modus).
    @ScaledMetric(relativeTo: .largeTitle) private var timerSize: CGFloat = WipelyFonts.timerBaseSize

    /// Infinity-Icon-Größe, gekoppelt an Dynamic Type.
    @ScaledMetric(relativeTo: .largeTitle) private var infinityIconSize: CGFloat = 80

    var body: some View {
        ZStack {
            // Hintergrund wie LiquidGlassOverlayView — Material + Dimmer
            ZStack {
                if reduceTransparency {
                    Color.black.opacity(0.98)
                } else {
                    Rectangle().fill(.ultraThinMaterial)
                    Color.black.opacity(0.55)
                }
            }
            .ignoresSafeArea()

            VStack(spacing: WipelySpacing.m) {
                Spacer()

                // Pulsierender Infinity-Indikator — dezent, kein Timer-Druck
                Image(systemName: "infinity")
                    .font(.system(size: infinityIconSize, weight: .light))
                    .foregroundStyle(accent)
                    .accessibilityHidden(true)

                Text(viewModel.elapsedDisplay)
                    .font(.system(size: timerSize, weight: .light, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.85))
                    .monospacedDigit()
                    .accessibilityLabel("Läuft seit \(viewModel.elapsedDisplay)")
                    .accessibilityAddTraits(.updatesFrequently)

                Text("Unendlichkeits-Modus")
                    .font(WipelyFonts.phaseLabel)
                    .foregroundStyle(.white.opacity(0.7))

                Spacer()

                // Unlock-Hinweis — in diesem Modus IMMER nur Ladekabel,
                // unabhängig von den Settings.
                VStack(spacing: WipelySpacing.s) {
                    Label(
                        "Zum Beenden: Ladekabel kurz abziehen und wieder einstecken",
                        systemImage: "cable.connector"
                    )
                }
                .font(WipelyFonts.tipText)
                .foregroundStyle(.white.opacity(0.65))
                .padding(.bottom, WipelySpacing.xl)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Zum Beenden des Unendlichkeits-Modus: Ladekabel kurz abziehen und wieder einstecken.")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}


// MARK: - Preview

#Preview("Unendlichkeits-Modus") {
    let vm = InfiniteCleanViewModel()
    vm.start()
    return InfiniteCleanOverlayView(viewModel: vm)
        .frame(width: 800, height: 500)
}
