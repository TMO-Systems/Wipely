//
//  WipelyFonts.swift
//  Wipely › Design › Tokens
//
//  Zentrale Schrift-Konstanten für die Wipely-UI.
//
//  Wir verwenden ausschließlich System-Fonts (SF Pro / SF Mono) — keine
//  Custom-Fonts. Vorteile: Dynamic Type funktioniert out-of-the-box,
//  keine Lizenzfragen, kleinere App-Binary, Apple-natives Look & Feel.
//
//  Drei Font-Kategorien:
//    - `.system(size:weight:design:)` → feste Größe. Nur für Display-Elemente
//      wie den Timer, wo eine bestimmte optische Dominanz gefordert ist.
//    - `.title2`, `.body` etc. → respektieren Dynamic Type (passen sich an
//      die Nutzer-Schriftgröße aus Bedienungshilfen an). Pflicht für Body-Text.
//

import SwiftUI

enum WipelyFonts {

    /// Basis-Größe des großen Countdown-Timers in Points. Wird mit
    /// `@ScaledMetric(relativeTo: .largeTitle)` in den Overlay-Views
    /// gekoppelt, damit der Timer bei Dynamic-Type-AX5 (Low-Vision-Modus)
    /// mitwächst. Monospaced für stabile Ziffern-Breite beim Countdown.
    static let timerBaseSize: CGFloat = 72

    /// Label für Phasen-Überschriften ("Phase 2 von 3: Trackpad reinigen").
    /// `title2` respektiert Dynamic Type — wird mit eingestellten
    /// Accessibility-Schriftgrößen (bis AX5) automatisch größer.
    static let phaseLabel: Font = .title2.weight(.medium)

    /// Fließ-Text für Reinigungs-Tipps und Beschreibungen.
    /// Standard-Body-Stil — Dynamic-Type-respektierend.
    static let tipText: Font = .body
}
