//
//  Phase.swift
//  Wipely › Features › Cleaning › FullClean
//
//  Die drei Reinigungs-Phasen der Rundum-Pflege: Tastatur → Trackpad →
//  Display. Jede Phase bringt ihre Dauer, ihren Anzeige-Namen und einen
//  Apple-konformen Reinigungs-Tipp mit.
//
//  ALLE PROPERTIES SIND `nonisolated`
//  Xcode 26's Default-Actor-Inferenz macht Types ohne explizite Isolation
//  implicit MainActor. Das bricht uns Default-Closure-Expressions wie
//  `{ $0.duration }`, die aus nicht-isoliertem Kontext (Parameter-Default
//  einer @escaping Closure) evaluiert werden. `nonisolated` sagt dem
//  Compiler: diese Properties haben null Side-Effects, dürfen von überall
//  aufgerufen werden. Ist für reine computed Werte immer sicher.
//

import Foundation


enum Phase: Int, CaseIterable, Sendable {

    case tastatur = 1
    case trackpad = 2
    case display = 3


    /// Anzeige-Label für Überschrift im Overlay.
    nonisolated var displayName: String {
        switch self {
        case .tastatur: String(localized: "Tastatur")
        case .trackpad: String(localized: "Trackpad")
        case .display:  String(localized: "Display")
        }
    }

    /// Dauer dieser Phase in Sekunden (Produktions-Default).
    nonisolated var duration: TimeInterval {
        switch self {
        case .tastatur: 60
        case .trackpad: 45
        case .display:  75
        }
    }

    /// Apple-konformer Reinigungs-Tipp für diese Phase.
    nonisolated var cleaningTip: String {
        switch self {
        case .tastatur:
            return String(localized:
                "Leicht angefeuchtetes Mikrofasertuch über die Tasten. Nicht direkt aufsprühen."
            )
        case .trackpad:
            return String(localized:
                "Trockenes oder nur sehr leicht feuchtes Tuch. Keine Scheuermittel, kein Alkohol."
            )
        case .display:
            return String(localized:
                "Trockenes Mikrofasertuch in sanften, kreisenden Bewegungen. Kein Druck."
            )
        }
    }

    /// Gibt true zurück, wenn diese Phase die Display-Reinigung ist.
    nonisolated var isDisplayPhase: Bool {
        self == .display
    }

    /// Die nächste Phase, oder nil wenn dies die letzte ist.
    nonisolated var next: Phase? {
        switch self {
        case .tastatur: .trackpad
        case .trackpad: .display
        case .display:  nil
        }
    }

    /// Gesamt-Dauer aller Phasen zusammen.
    nonisolated static var totalDuration: TimeInterval {
        allCases.reduce(0) { $0 + $1.duration }
    }
}
