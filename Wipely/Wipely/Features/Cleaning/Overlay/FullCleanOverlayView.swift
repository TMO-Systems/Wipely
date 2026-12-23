//
//  FullCleanOverlayView.swift
//  Wipely › Features › Cleaning › Overlay
//
//  Das Overlay für die Rundum-Pflege. Zeigt:
//    - Drei Phasen-Kreise oben (aktuelle + abgeschlossene Phasen in Mint,
//      offene Phasen gedimmt)
//    - Großer Countdown für die aktuelle Phase
//    - Phasen-Name („Tastatur", „Trackpad", „Display")
//    - Apple-konformer Reinigungs-Tipp
//    - Unlock-Hinweis ganz unten (falls Ladekabel-Zyklus aktiv)
//
//  Hintergrund wechselt zwischen Liquid-Glass-dunkel (Phase 1 + 2) und
//  Pure-Black (Phase 3, Display-Reinigung).
//

import SwiftUI


struct FullCleanOverlayView: View {

    let viewModel: FullCleanViewModel

    @Environment(AppSettings.self) private var appSettings
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.wipelyAccent) private var accent

    /// Timer-Font-Größe, gekoppelt an Dynamic Type (Low-Vision-Modus).
    @ScaledMetric(relativeTo: .largeTitle) private var timerSize: CGFloat = WipelyFonts.timerBaseSize

    var body: some View {
        ZStack {
            // Hintergrund — pure schwarz für Display-Phase (maximaler
            // Kontrast gegen Fingerabdrücke), sonst Material-Blur (M3.7).
            backgroundLayer
                .ignoresSafeArea()
                .animation(.easeInOut(duration: reduceMotion ? 0 : 0.5), value: viewModel.currentPhase)

            VStack(spacing: WipelySpacing.m) {

                // Phasen-Indikator oben
                PhaseIndicator(currentPhase: viewModel.currentPhase)
                    .padding(.top, WipelySpacing.xl)

                Spacer()

                Text("\(viewModel.phaseRemainingSeconds)")
                    .font(.system(size: timerSize, weight: .light, design: .monospaced))
                    .foregroundStyle(accent)
                    .monospacedDigit()
                    .accessibilityLabel("Noch \(viewModel.phaseRemainingSeconds) Sekunden in Phase \(viewModel.currentPhase.displayName)")
                    .accessibilityAddTraits(.updatesFrequently)

                // Phasen-Name
                Text(viewModel.currentPhase.displayName)
                    .font(WipelyFonts.phaseLabel)
                    .foregroundStyle(.white.opacity(0.9))
                    .accessibilityHidden(true)  // per Announcement bereits vorgelesen

                // Tipp zur aktuellen Phase
                Text(viewModel.currentPhase.cleaningTip)
                    .font(WipelyFonts.tipText)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, WipelySpacing.xl)
                    .frame(maxWidth: 600)
                    .accessibilityLabel("Reinigungs-Tipp: \(viewModel.currentPhase.cleaningTip)")

                Spacer()

                // Unlock-Hinweise ganz unten — nur für aktivierte Methoden
                VStack(spacing: WipelySpacing.s) {
                    if appSettings.chargerCycleEnabled {
                        Label(
                            "Ladekabel kurz ab- und wieder anstecken",
                            systemImage: "cable.connector"
                        )
                    }
                }
                .font(WipelyFonts.tipText)
                .foregroundStyle(.white.opacity(0.5))
                .padding(.bottom, WipelySpacing.xl)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(unlockHintsAccessibilityLabel)
            }
        }
    }

    /// Ab M3.7: Display-Phase = pures Schwarz (Fingerabdruck-Erkennung),
    /// Tastatur/Trackpad-Phasen = Material-Blur mit Dimm-Overlay. Bei
    /// Reduce-Transparency fällt das Material auf solides Dunkel zurück.
    @ViewBuilder
    private var backgroundLayer: some View {
        if viewModel.currentPhase.isDisplayPhase {
            Color.black
        } else if reduceTransparency {
            Color.black.opacity(0.98)
        } else {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Color.black.opacity(0.55)
            }
        }
    }

    /// Accessibility-Label für den Unlock-Hinweis-Block.
    private var unlockHintsAccessibilityLabel: String {
        if appSettings.chargerCycleEnabled {
            return "Zum vorzeitigen Beenden: Ladekabel kurz abziehen und wieder einstecken"
        } else {
            return ""  // keine Unlock-Methoden angeboten, nur Timer
        }
    }
}


// MARK: - Phasen-Indikator (private Sub-View)

/// Drei Kreise horizontal. Abgeschlossene und aktuelle Phase = mint gefüllt,
/// kommende Phasen = dezent gedimmt.
private struct PhaseIndicator: View {
    let currentPhase: Phase

    @Environment(\.wipelyAccent) private var accent

    var body: some View {
        HStack(spacing: WipelySpacing.m) {
            ForEach(Phase.allCases, id: \.self) { phase in
                Circle()
                    .fill(fillColor(for: phase))
                    .frame(width: 12, height: 12)
                    .accessibilityLabel(accessibilityLabel(for: phase))
            }
        }
    }

    private func fillColor(for phase: Phase) -> Color {
        if phase.rawValue <= currentPhase.rawValue {
            return accent
        } else {
            return WipelyColors.warmGray.opacity(0.4)
        }
    }

    private func accessibilityLabel(for phase: Phase) -> String {
        if phase == currentPhase {
            return "Aktuelle Phase: \(phase.displayName)"
        } else if phase.rawValue < currentPhase.rawValue {
            return "\(phase.displayName) abgeschlossen"
        } else {
            return "\(phase.displayName) steht noch aus"
        }
    }
}


// MARK: - Preview

#Preview("Phase 1 — Tastatur") {
    let viewModel = FullCleanViewModel()
    viewModel.startWithDefaultPhases(
        phaseDurationProvider: { _ in 10 },
        onPhaseChange: { _ in },
        onFinished: {}
    )
    return FullCleanOverlayView(viewModel: viewModel)
        .frame(width: 800, height: 500)
        .environment(AppSettings())
}
