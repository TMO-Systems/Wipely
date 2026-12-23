//
//  HapticsPlayer.swift
//  Wipely › Core › Haptics
//
//  Dünner Wrapper um `NSHapticFeedbackManager` für Trackpad-Haptik. Macht
//  visuelle Ereignisse zusätzlich spürbar — WCAG 2.2 AAA empfiehlt
//  Haptik parallel zu allen User-relevanten Events (1.3.5-Äquivalent für
//  Native-Apps + 2.5.7-ähnliche Überlegungen zu Multi-Modal-Feedback).
//
//  VERWENDUNG
//    HapticsPlayer.shared.play(.start)
//
//  macOS-HINWEIS
//  Trackpad-Haptik gibt es nur auf Force-Touch-fähigen Geräten. Der
//  Performer entscheidet selbst, ob er tatsächlich vibriert — Nicht-
//  Force-Touch-Trackpads sind No-op, was exakt unser gewünschtes
//  Verhalten ist. Kein explizites Feature-Gate nötig.
//
//  Alle Events laufen auf dem Main-Actor, weil das `NSHapticFeedbackManager`-
//  API ohnehin auf Main lebt.
//

import AppKit


@MainActor
enum HapticPattern {
    /// Leichter Tap: Start einer Reinigung, Button-Bestätigung.
    case start
    /// Medium-Tap: Phasen-Wechsel im FullClean.
    case phaseChange
    /// Doppeltes Alignment-Signal: Abschluss eines Rituals.
    case completion
    /// Level-Change: Abbruch (Ladekabel, Notfall).
    case abort
    /// Sehr leichter Tap: UI-Auswahl im Hauptfenster oder Settings
    /// (Preset-Karte angetippt, Theme-Picker, Streak-Pill etc.). Bleibt
    /// bewusst dezent, weil's bei Maus-Klicks nicht aufdringlich werden
    /// darf — Force-Touch-Trackpad gibt's nur als Bonus oben drauf.
    case selection
}


@MainActor
final class HapticsPlayer {

    static let shared = HapticsPlayer()

    private let performer = NSHapticFeedbackManager.defaultPerformer

    private init() {}


    /// Spielt das zu `pattern` passende Feedback ab. Ist auf Trackpads
    /// ohne Force-Touch ein No-op.
    func play(_ pattern: HapticPattern) {
        switch pattern {
        case .start:
            performer.perform(.alignment, performanceTime: .now)
        case .phaseChange:
            performer.perform(.alignment, performanceTime: .now)
        case .completion:
            // Zwei kurze Taps hintereinander — „Haken gesetzt"-Gefühl
            performer.perform(.alignment, performanceTime: .now)
            performer.perform(.levelChange, performanceTime: .drawCompleted)
        case .abort:
            performer.perform(.levelChange, performanceTime: .now)
        case .selection:
            // `.alignment` ist auf macOS das leichteste der drei
            // FeedbackPatterns — perfekt für reine UI-Selektion.
            performer.perform(.alignment, performanceTime: .default)
        }
    }
}
