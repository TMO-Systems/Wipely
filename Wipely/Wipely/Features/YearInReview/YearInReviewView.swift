//
//  YearInReviewView.swift
//  Wipely › Features › YearInReview
//
//  Der Jahresrückblick-Dialog. Wird als Sheet über dem MainWindow
//  präsentiert. Zeigt Stats des Vorjahres als große, freundliche
//  Zahlen + einen Teilen-Button, der das gerenderte Panel als PNG
//  via Standard-Share-Sheet weitergibt.
//
//  MVP-GRUNDGERÜST
//  Bewusst schlicht. Kein animierter Number-Counter, keine Heatmap,
//  keine Achievements — das kommt in Phase 5. Jetzt geht's darum, dass
//  der Rückblick existiert, lesbar ist und geteilt werden kann.
//

import SwiftUI


struct YearInReviewView: View {

    @Environment(\.wipelyAccent) private var accent

    let statistics: YearInReviewStatistics
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: WipelySpacing.l) {

            // MARK: Header
            VStack(spacing: WipelySpacing.s) {
                Text("Dein Wipely-Jahr")
                    .font(.largeTitle).fontWeight(.semibold)
                Text(String(statistics.year))
                    .font(.title2)
                    .foregroundStyle(accent)
            }
            .padding(.top, WipelySpacing.l)

            // MARK: Stats — als teilbares Panel
            shareablePanel
                .padding(.horizontal, WipelySpacing.l)

            Spacer()

            // MARK: Actions
            HStack(spacing: WipelySpacing.m) {
                ShareLink(
                    item: sharableImage,
                    preview: SharePreview(
                        "Mein Wipely-Jahr \(statistics.year)",
                        image: sharableImage
                    )
                ) {
                    Label("Teilen", systemImage: "square.and.arrow.up")
                        .padding(.horizontal, WipelySpacing.s)
                }
                .controlSize(.large)
                .buttonStyle(.bordered)

                Button {
                    onDismiss()
                } label: {
                    Text("Schließen")
                        .padding(.horizontal, WipelySpacing.m)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .tint(accent)
            }
            .padding(.bottom, WipelySpacing.l)
        }
        .frame(minWidth: 520, minHeight: 560)
    }


    // MARK: - Shareable Panel

    /// Das eigentliche Stats-Panel — sowohl direkt im Sheet gezeigt als
    /// auch via ImageRenderer zu einem Bild für den ShareLink gemacht.
    private var shareablePanel: some View {
        VStack(alignment: .leading, spacing: WipelySpacing.l) {
            StatRow(
                label: "Reinigungen",
                value: "\(statistics.totalSessions)",
                hint: "abgeschlossen"
            )

            StatRow(
                label: "Gesamtzeit",
                value: totalDurationFormatted,
                hint: "bewusst gepflegt"
            )

            if let preset = statistics.mostUsedPreset {
                StatRow(
                    label: "Lieblings-Modus",
                    value: presetDisplayName(preset),
                    hint: "am häufigsten gewählt"
                )
            }

            StatRow(
                label: "Längste Session",
                value: longestSessionFormatted,
                hint: "am Stück"
            )
        }
        .padding(WipelySpacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(WipelyColors.warmGray.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(WipelyColors.warmGray.opacity(0.18), lineWidth: 1)
        )
    }


    // MARK: - Formatierung

    private var totalDurationFormatted: String {
        let minutes = Int(statistics.totalDuration / 60)
        if minutes >= 60 {
            let hours = Double(minutes) / 60
            return String(format: "%.1f Std", hours)
        }
        return "\(minutes) Min"
    }

    private var longestSessionFormatted: String {
        let seconds = Int(statistics.longestSession)
        if seconds >= 60 {
            let minutes = seconds / 60
            let rest = seconds % 60
            return rest == 0 ? "\(minutes) Min" : "\(minutes) Min \(rest) Sek"
        }
        return "\(seconds) Sek"
    }

    /// Übersetzt Preset-Raw-Strings in sprechende Labels. Zentrale Stelle,
    /// falls weitere Presets dazukommen (Phase-5-Preset-Editor).
    private func presetDisplayName(_ raw: String) -> String {
        switch raw {
        case "quickClean": return "Schnellreinigung"
        case "fullClean":  return "Rundum-Pflege"
        case "infinite":   return "Unendlichkeit"
        default:           return raw
        }
    }


    // MARK: - Share-Image

    /// Rendert das `shareablePanel` als `Image`, wie es der ShareLink
    /// erwartet. `ImageRenderer` ist die SwiftUI-Variante von
    /// NSView-Snapshot — einfacher, typsicherer, und gleich im richtigen
    /// Format. Fallback auf leeres Bild, falls Rendering mal schiefgeht.
    @MainActor
    private var sharableImage: Image {
        let renderer = ImageRenderer(content:
            shareablePanel
                .padding(WipelySpacing.l)
                .background(Color.white)
                .frame(width: 600)
        )
        renderer.scale = 2  // Retina-fähig

        if let nsImage = renderer.nsImage {
            return Image(nsImage: nsImage)
        }
        return Image(systemName: "square.and.arrow.up")
    }
}


// MARK: - Stat-Row

private struct StatRow: View {
    let label: String
    let value: String
    let hint: String

    @Environment(\.wipelyAccent) private var accent

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.callout)
                    .foregroundStyle(WipelyColors.warmGray)
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(WipelyColors.warmGray.opacity(0.7))
            }

            Spacer()

            Text(value)
                .font(.title2.weight(.semibold))
                .foregroundStyle(accent)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label): \(value), \(hint)")
    }
}


// MARK: - Preview

#Preview("Jahresrückblick mit Daten") {
    YearInReviewView(
        statistics: YearInReviewStatistics(
            year: 2025,
            totalSessions: 87,
            totalDuration: 87 * 60 * 2.5,  // ~217 min
            mostUsedPreset: "quickClean",
            longestSession: 180
        ),
        onDismiss: {}
    )
}
