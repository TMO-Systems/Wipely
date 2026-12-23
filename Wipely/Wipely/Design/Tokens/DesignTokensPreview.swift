//
//  DesignTokensPreview.swift
//  Wipely › Design › Tokens
//
//  Rein für die Xcode-Canvas-Preview gedacht — zeigt alle Design-Tokens
//  auf einen Blick, in Light und Dark Mode nebeneinander. Hilft als visuelle
//  Absicherung bei Token-Änderungen und als Dokumentation.
//
//  Diese Datei wird NICHT ins UI der App eingebunden. Reines Entwickler-Tool.
//  Swift-Preview-System: `#Preview { ... }` (macOS 14+) ersetzt das alte
//  `PreviewProvider`-Protokoll. Man darf mehrere `#Preview`-Blöcke pro Datei
//  haben — Xcode zeigt sie nebeneinander in der Canvas.
//
//  Öffnen: Canvas einblenden mit ⌥⌘↩ (in Xcode, mit dieser Datei aktiv).
//

import SwiftUI

// `private struct` — nur in dieser Datei sichtbar. Wie `private class` in PHP,
// nur dass Swift `private` sogar auf File-Ebene erzwingt (nicht auf Class-Ebene).
private struct ColorSwatch: View {
    let name: String
    let color: Color

    var body: some View {
        HStack(spacing: WipelySpacing.m) {
            RoundedRectangle(cornerRadius: 8)
                .fill(color)
                .frame(width: 64, height: 64)
                .overlay(
                    // Dünne Umrandung, damit helle Farben auf hellem Hintergrund
                    // (und umgekehrt) überhaupt sichtbar sind.
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.gray.opacity(0.3), lineWidth: 1)
                )
            Text(name)
                .font(WipelyFonts.tipText)
        }
    }
}

private struct DesignTokensShowcase: View {
    var body: some View {
        VStack(alignment: .leading, spacing: WipelySpacing.l) {

            // Fonts — Überschrift + Timer-Display
            VStack(alignment: .leading, spacing: WipelySpacing.s) {
                Text("Wipely Design Tokens")
                    .font(WipelyFonts.phaseLabel)
                Text("60")
                    .font(.system(size: WipelyFonts.timerBaseSize, weight: .light, design: .monospaced))
                    .foregroundStyle(WipelyColors.mint)
                    .monospacedDigit()
            }

            Divider()

            // Farben
            VStack(alignment: .leading, spacing: WipelySpacing.s) {
                Text("Farben (Light/Dark adaptiv)")
                    .font(WipelyFonts.phaseLabel)
                ColorSwatch(name: "mint",         color: WipelyColors.mint)
                ColorSwatch(name: "warmGray",     color: WipelyColors.warmGray)
                ColorSwatch(name: "overlayBlack", color: WipelyColors.overlayBlack)
            }

            Divider()

            // Tipp-Text (Beispiel für Body-Typografie)
            Text("Reinige sanft mit einem Mikrofasertuch. Kein Spray direkt aufs Display.")
                .font(WipelyFonts.tipText)
                .foregroundStyle(WipelyColors.warmGray)
                .frame(maxWidth: 320, alignment: .leading)
        }
        .padding(WipelySpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// Zwei Previews nebeneinander — Light und Dark. Xcode rendert beide in der Canvas.
#Preview("Light Mode") {
    DesignTokensShowcase()
        .preferredColorScheme(.light)
}

#Preview("Dark Mode") {
    DesignTokensShowcase()
        .preferredColorScheme(.dark)
}
