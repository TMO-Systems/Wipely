//
//  BadgeUnlockToast.swift
//  Wipely › Features › Statistics
//
//  Slide-in-Toast am unteren Bildschirmrand, der erscheint, sobald ein
//  Badge live freigeschaltet wird (beim Abschluss einer Reinigung).
//
//  Auto-Dismiss nach 3 s, Reduce-Motion-Fallback (Opacity statt Slide),
//  parallel `AccessibilityNotification.Announcement`. Keine Interaktion
//  nötig — das Toast verschwindet allein, der User kann es ignorieren.
//

import SwiftUI


@MainActor
@Observable
final class BadgeUnlockNotifier {

    /// Aktuell anzuzeigendes Badge. Nil = kein Toast sichtbar.
    /// Wird vom Caller (MainWindowViewModel) gesetzt, wenn ein neues
    /// Badge erkannt wurde, und vom Toast-View nach Auto-Dismiss
    /// wieder auf nil gesetzt.
    var pendingBadge: Badge?

    /// Queue für mehrere gleichzeitig freigeschaltete Badges. Wird
    /// abgearbeitet, sobald `pendingBadge` wieder nil ist (das Toast
    /// dismissed sich und zieht den nächsten nach).
    private var queue: [Badge] = []


    /// Reiht ein Badge zum Anzeigen ein. Wenn aktuell nichts läuft,
    /// erscheint es sofort; sonst hinten in die Queue.
    func enqueue(_ badge: Badge) {
        if pendingBadge == nil {
            pendingBadge = badge
        } else {
            queue.append(badge)
        }
    }

    /// Reiht mehrere Badges in die übergebene Reihenfolge ein.
    func enqueue(_ badges: [Badge]) {
        for badge in badges { enqueue(badge) }
    }

    /// Aktuelles Toast schließen — der View ruft das nach Auto-Dismiss.
    /// Falls die Queue noch Badges hat, springt das nächste rein.
    func dismissCurrent() {
        if !queue.isEmpty {
            pendingBadge = queue.removeFirst()
        } else {
            pendingBadge = nil
        }
    }
}


// MARK: - View

struct BadgeUnlockToast: View {
    @Environment(\.wipelyAccent) private var accent


    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let badge: Badge
    let onDismiss: () -> Void

    @State private var isVisible: Bool = false

    var body: some View {
        HStack(spacing: WipelySpacing.m) {
            ZStack {
                Circle()
                    .fill(accent.opacity(0.18))
                    .frame(width: 48, height: 48)
                Image(systemName: badge.iconName)
                    .font(.title2)
                    .foregroundStyle(accent)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Badge freigeschaltet")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(badge.displayName)
                    .font(.headline)
            }

            Spacer(minLength: WipelySpacing.s)
        }
        .padding(WipelySpacing.m)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(accent.opacity(0.35), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.12), radius: 12, x: 0, y: 4)
        .frame(maxWidth: 360)
        .opacity(isVisible ? 1 : 0)
        .offset(y: reduceMotion || isVisible ? 0 : 24)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "Badge freigeschaltet: \(badge.displayName)"))
        .onAppear {
            withAnimation(reduceMotion ? .easeIn(duration: 0.15) : .spring(duration: 0.4, bounce: 0.2)) {
                isVisible = true
            }
            // Parallel: VoiceOver-Ansage
            AccessibilityNotification.Announcement(
                String(localized: "Badge freigeschaltet: \(badge.displayName)")
            ).post()
            // Auto-Dismiss nach 3 s
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .easeOut(duration: 0.3)) {
                    isVisible = false
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    onDismiss()
                }
            }
        }
    }
}
