//
//  BlackOverlayView.swift
//  Wipely › Features › Cleaning › Overlay
//
//  Pure-Black-Overlay für die Display-Reinigungs-Phase. Der gesamte
//  Bildschirm wird schwarz, damit der User Reflexionen und Fingerabdrücke
//  auf dem Glas sehen kann. Nur ein kleiner Countdown in der Ecke und ein
//  dezent pulsierender Mint-Punkt als Lebenszeichen.
//
//  UX-PHILOSOPHIE
//  Möglichst wenig visuelles Rauschen. Der User soll beim Putzen nicht
//  abgelenkt werden, aber trotzdem sehen, wie lange noch zu putzen ist
//  und dass die App noch läuft (Puls-Punkt = "Wipely lebt").
//

import SwiftUI


struct BlackOverlayView: View {
    @Environment(\.wipelyAccent) private var accent


    let viewModel: QuickCleanViewModel

    /// Lokaler State für die Puls-Animation. @State ist View-lokal und bleibt
    /// erhalten, solange der View im Tree ist.
    @State private var isPulsing = false

    /// Accessibility-Environment: bei aktivem Reduce-Motion wird die Puls-
    /// Animation ausgeschaltet (statischer Punkt).
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            // Pure Black — kein Alpha, kein Material. Deckt alles ab,
            // was der Compositor anzeigen könnte.
            Color.black.ignoresSafeArea()

            // Countdown: klein, unten-links, weiß-transluzent
            VStack {
                Spacer()
                HStack {
                    Text("\(viewModel.remainingSeconds)s")
                        .font(.system(.caption, design: .monospaced, weight: .light))
                        .foregroundStyle(.white.opacity(0.55))
                        .accessibilityLabel("Noch \(viewModel.remainingSeconds) Sekunden Display-Reinigung")
                        .accessibilityAddTraits(.updatesFrequently)
                    Spacer()
                }
            }
            .padding(WipelySpacing.xl)

            // Puls-Punkt: unten-rechts, Mint, dezent
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Circle()
                        .fill(accent)
                        .frame(width: 10, height: 10)
                        .opacity(isPulsing ? 0.25 : 0.75)
                        .animation(
                            reduceMotion
                                ? .linear(duration: 0)
                                : .easeInOut(duration: 1.6).repeatForever(autoreverses: true),
                            value: isPulsing
                        )
                }
            }
            .padding(WipelySpacing.xl)
            .accessibilityHidden(true)  // rein dekorativ
        }
        .onAppear {
            // Animation starten nach Erscheinen, sonst springt der Puls
            // vom Initialwert ohne Animation.
            isPulsing = true
        }
    }
}


// MARK: - Preview

#Preview("Display-Phase Countdown") {
    let viewModel = QuickCleanViewModel()
    viewModel.start(duration: 15, onFinished: {})
    return BlackOverlayView(viewModel: viewModel)
        .frame(width: 800, height: 500)
}
