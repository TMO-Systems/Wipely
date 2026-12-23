//
//  CompletionMomentView.swift
//  Wipely › Features › CompletionMoment
//
//  Das kleine Abschluss-Panel nach einer erfolgreichen Reinigung. Schwebt
//  mittig über dem Hauptfenster, zeigt „Gereinigt." + Session-Zähler, und
//  blendet sich nach 2.5s automatisch wieder aus.
//
//  OPTIK
//  - Material-Hintergrund (`.ultraThinMaterial`) für den Glas-Effekt. Unter
//    macOS 26 rendert SwiftUI das automatisch als Liquid Glass. Vor macOS 26
//    ist es einfach ein freundlicher Blur — auch ok.
//  - Mint-Häkchen oben, damit der positive Moment sofort lesbar ist.
//  - Reduce-Transparency-Fallback: volles `WipelyColors.warmGray`-Feld.
//
//  ACCESSIBILITY
//  - Voller Announcement via `AccessibilityNotification.Announcement`, damit
//    VoiceOver-User das Ergebnis auch hören (der Glas-Moment ist kurz und
//    könnte sonst übersehen werden).
//  - Reduce-Motion: kein Fade, sondern sofortiger Ein-/Ausblende-Schnitt.
//

import SwiftUI


struct CompletionMomentView: View {

    let viewModel: CompletionMomentViewModel

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.wipelyAccent) private var accent

    /// Mint-Siegel-Größe skaliert mit Dynamic Type (Low-Vision-Modus).
    @ScaledMetric(relativeTo: .largeTitle) private var sealSize: CGFloat = 44

    var body: some View {
        ZStack {
            if viewModel.isVisible {
                panel
                    .transition(transition)
                    .onAppear {
                        AccessibilityNotification.Announcement(
                            "Gereinigt. Session \(viewModel.sessionNumber)."
                        ).post()
                    }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: viewModel.isVisible)
        .allowsHitTesting(false)  // der Moment ist rein dekorativ, blockt nichts
    }


    // MARK: - Panel

    private var panel: some View {
        VStack(spacing: WipelySpacing.m) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: sealSize))
                .foregroundStyle(accent)
                .accessibilityHidden(true)

            Text("Gereinigt.")
                .font(.title.weight(.semibold))

            Text("Session \(viewModel.sessionNumber)")
                .font(WipelyFonts.tipText)
                .foregroundStyle(WipelyColors.warmGray)
        }
        .padding(.horizontal, WipelySpacing.xl)
        .padding(.vertical, WipelySpacing.l)
        .background(panelBackground)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(WipelyColors.warmGray.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.12), radius: 14, y: 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Reinigung abgeschlossen. Session \(viewModel.sessionNumber).")
    }

    @ViewBuilder
    private var panelBackground: some View {
        if reduceTransparency {
            // Solider Fallback, damit auch ohne Transparenz-Effekt lesbar
            WipelyColors.warmGray.opacity(0.18)
        } else {
            Rectangle().fill(.ultraThinMaterial)
        }
    }


    // MARK: - Transition

    /// Reduce-Motion: harter Ein-/Ausschnitt. Sonst: sanftes Fade mit
    /// leichtem Upward-Slide — zwei Pixel reichen, um den Moment lebendig
    /// wirken zu lassen, ohne vestibulär zu werden.
    private var transition: AnyTransition {
        if reduceMotion {
            return .opacity
        } else {
            return .opacity.combined(with: .move(edge: .bottom))
        }
    }
}


// MARK: - Preview

#Preview("Sichtbar") {
    let vm = CompletionMomentViewModel(displayDuration: 60)  // Preview: lange sichtbar
    vm.show(sessionNumber: 42)
    return CompletionMomentView(viewModel: vm)
        .frame(width: 500, height: 400)
}
