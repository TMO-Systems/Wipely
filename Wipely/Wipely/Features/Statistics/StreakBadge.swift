//
//  StreakBadge.swift
//  Wipely › Features › Statistics
//
//  Kleines Streak-Pill für die obere Ecke des Hauptfensters. Zeigt das
//  Flammen-Icon + die aktuelle Streak in Tagen.
//
//  Klick auf das Pill öffnet das Statistik-Fenster (`openWindow(id:)`).
//  Falls keine Streak (current = 0), zeigen wir das Pill mit dezenter
//  Farbe — kein „Du hast keinen Streak"-Schamfinger, sondern eine sanfte
//  Einladung zum Reinigen.
//

import SwiftUI


struct StreakBadge: View {
    @Environment(\.wipelyAccent) private var accent


    @Environment(AppSettings.self) private var settings
    @Environment(\.openWindow) private var openWindow

    let currentStreak: Int

    var body: some View {
        Button {
            openWindow(id: "statistics")
        } label: {
            HStack(spacing: WipelySpacing.s) {
                Image(systemName: currentStreak > 0 ? "flame.fill" : "flame")
                    .font(.callout)
                    .foregroundStyle(currentStreak > 0 ? accent : .secondary)
                Text(streakText)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(currentStreak > 0 ? .primary : .secondary)
            }
            .padding(.horizontal, WipelySpacing.m)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(WipelyColors.warmGray.opacity(currentStreak > 0 ? 0.12 : 0.06))
            )
            .overlay(
                Capsule()
                    .strokeBorder(WipelyColors.warmGray.opacity(0.18), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint(String(localized: "Öffnet das Statistik-Fenster"))
    }

    private var streakText: String {
        if currentStreak == 0 {
            return String(localized: "Statistiken")
        }
        return String(localized: "\(currentStreak) Tage Streak")
    }

    private var accessibilityText: String {
        if currentStreak == 0 {
            return String(localized: "Statistiken öffnen")
        }
        return String(localized: "Aktuelle Streak: \(currentStreak) Tage")
    }
}
