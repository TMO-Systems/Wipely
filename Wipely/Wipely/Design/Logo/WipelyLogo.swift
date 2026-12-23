//
//  WipelyLogo.swift
//  Wipely › Design › Logo
//
//  Vektorgrafisches App-Logo als SwiftUI-View. Verwendbar in:
//    - MainWindow-Header (im kleinen Format)
//    - Onboarding-Willkommen (größer)
//    - Completion-Moment-Panel (klein)
//    - Debug-Icon-Export für das App-Icon im Asset Catalog
//
//  WARUM SWIFTUI-VIEW STATT STATISCHES PNG?
//  - Skaliert verlustfrei von 12 pt bis 1024 pt ohne Artefakte
//  - Nutzt Light/Dark automatisch über WipelyColors.mint
//  - Zentrale Stelle für visuelle Identität; Anpassungen an einer Stelle
//  - Der PNG-Export (siehe WipelyLogoExporter) rendert bei Bedarf alle
//    Größen fürs App-Icon — macOS 26 akzeptiert 1024×1024 als Single-
//    Size-Icon und generiert die anderen Varianten selbst.
//
//  IKONOGRAFIE
//  Mint-Squircle (macOS-App-Icon-Grundform) mit drei leicht gebogenen
//  Ripple-Linien als Wisch-Andeutung. Die oberste Linie ist am kräftigsten,
//  die unteren blassen ab — wie eine auslaufende Bewegung. Kein Text im
//  Icon; der App-Name steht daneben im UI oder unterhalb im Dock.
//

import SwiftUI


/// Haupt-Logo-View. `size` bestimmt Breite + Höhe; alle internen Proportionen
/// sind relativ berechnet, also optisch identisch bei 16 pt wie bei 1024 pt.
struct WipelyLogo: View {

    /// Theme-getriebene Akzent-Farbe für den Squircle-Hintergrund.
    /// Wechselt live mit dem aktiven Theme. Beim App-Icon-Export
    /// (`Style.appIcon` über `WipelyLogoExporter`) sorgt der Render
    /// für Mint, weil das exportierte Icon im Asset-Catalog statisch ist.
    @Environment(\.wipelyAccent) private var accent

    /// Gewünschte Kantenlänge in Points.
    let size: CGFloat

    /// Ob das Icon für den App-Icon-Export (rechteckiger Squircle, kein
    /// transparenter Rand) oder für Inline-Nutzung (mit natürlichem Padding)
    /// gedacht ist. Beim App-Icon soll der Mint-Hintergrund bis zum Rand
    /// reichen; Inline darf Luft haben.
    let style: Style

    enum Style {
        /// Für App-Icon-Export: Squircle füllt den kompletten Frame
        /// (macOS rundet später via Mask auf die Standard-App-Icon-Form).
        case appIcon
        /// Für In-App-Nutzung: leichtes Padding um den Squircle, kein
        /// Hintergrund über den Shape hinaus.
        case inline
    }

    init(size: CGFloat, style: Style = .inline) {
        self.size = size
        self.style = style
    }

    var body: some View {
        ZStack {
            // Squircle-Grundform in der aktuellen Theme-Akzentfarbe.
            // Mint ist der Default; bei einem Theme-Wechsel zieht das
            // Logo mit (Forest, Sunset, Lavender, Ocean) — User-
            // Erwartung ist, dass die Theme-Farbe konsistent durch
            // die ganze UI wandert, inkl. Logo. AAA-Kontraste sind
            // pro Theme bereits bei der Farb-Auswahl getestet.
            RoundedRectangle(cornerRadius: size * cornerRadiusRatio, style: .continuous)
                .fill(accent)
                .shadow(
                    color: .black.opacity(style == .inline ? 0.12 : 0),
                    radius: size * 0.04,
                    y: size * 0.02
                )

            // Drei Ripple-Linien, gestaffelt
            RippleLines(size: size)
        }
        .frame(width: size, height: size)
        .padding(style == .inline ? size * 0.04 : 0)
        .accessibilityLabel("Wipely-Logo")
    }

    /// macOS-App-Icon-Eckradius ≈ 22.5 % der Breite (empirisch aus
    /// Apple's SF-Icon-Template-Größen).
    private var cornerRadiusRatio: CGFloat { 0.225 }
}


// MARK: - Ripple-Linien

/// Drei parallele gebogene Linien, die eine Wisch-/Welle-Bewegung andeuten.
/// Oberste Linie voll deckend, untere leicht ausblassend — wie der
/// Nachzieh-Effekt einer Wisch-Geste.
private struct RippleLines: View {
    let size: CGFloat

    var body: some View {
        Canvas { ctx, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height

            // Arbeits-Rechteck: mittige 60% × 50% der Fläche — gibt den
            // Linien Luft nach oben/unten
            let rect = CGRect(
                x: w * 0.20,
                y: h * 0.30,
                width: w * 0.60,
                height: h * 0.40
            )

            let strokeWidth = w * 0.055  // ~5.5% der Icon-Breite

            // Opacity pro Linie: oben kräftig, unten dezent
            let opacities: [Double] = [1.0, 0.72, 0.42]

            for (index, opacity) in opacities.enumerated() {
                let yOffset = rect.height * (CGFloat(index) / CGFloat(opacities.count - 1))
                let path = Path { p in
                    // Sanfte Welle: Start links-unten, Kontrollpunkte mittig
                    // hoch/runter, Ende rechts-unten
                    let startY = rect.minY + yOffset
                    p.move(to: CGPoint(x: rect.minX, y: startY))
                    p.addCurve(
                        to: CGPoint(x: rect.maxX, y: startY),
                        control1: CGPoint(x: rect.minX + rect.width * 0.33, y: startY - rect.height * 0.22),
                        control2: CGPoint(x: rect.minX + rect.width * 0.66, y: startY + rect.height * 0.22)
                    )
                }
                ctx.stroke(
                    path,
                    with: .color(.white.opacity(opacity)),
                    style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round, lineJoin: .round)
                )
            }
        }
    }
}


// MARK: - Preview

#Preview("Logo-Größen") {
    VStack(spacing: 24) {
        HStack(spacing: 24) {
            WipelyLogo(size: 24)
            WipelyLogo(size: 48)
            WipelyLogo(size: 96)
        }
        WipelyLogo(size: 256)
        WipelyLogo(size: 512, style: .appIcon)
            .frame(width: 300, height: 300)
    }
    .padding()
    .background(Color.gray.opacity(0.1))
}
