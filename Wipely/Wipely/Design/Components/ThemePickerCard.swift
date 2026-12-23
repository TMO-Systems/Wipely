//
//  ThemePickerCard.swift
//  Wipely › Design › Components
//
//  Wiederverwendbare Theme-Vorschau-Kachel: Accent-Farb-Kreis plus
//  Theme-Name. Wird in Settings („Erscheinungsbild") und Onboarding
//  („Theme") identisch verwendet.
//

import SwiftUI


struct ThemePickerCard: View {
    let theme: Theme
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: WipelySpacing.s) {
                ZStack {
                    Circle()
                        .fill(theme.accentColor)
                        .frame(width: 36, height: 36)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    isSelected ? theme.accentColor : WipelyColors.warmGray.opacity(0.2),
                                    lineWidth: isSelected ? 3 : 1
                                )
                                .padding(-4)
                        )
                }
                .frame(height: 44)

                Text(theme.displayName)
                    .font(.caption)
                    .fontWeight(isSelected ? .semibold : .regular)
            }
            .frame(minWidth: 70)
            .padding(.vertical, WipelySpacing.s)
            .padding(.horizontal, WipelySpacing.s)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(WipelyColors.warmGray.opacity(isSelected ? 0.12 : 0.05))
            )
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .accessibilityLabel("\(theme.displayName). \(theme.tagline)")
        .accessibilityHint(isSelected ? "Aktuell ausgewählt" : "Zum Auswählen antippen")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
