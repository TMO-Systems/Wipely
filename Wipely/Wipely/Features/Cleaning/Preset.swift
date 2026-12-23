//
//  Preset.swift
//  Wipely › Features › Cleaning
//
//  Werte-Typ für die drei Reinigungs-Presets. Obwohl wir in M1.3 nur den
//  .quickClean-Fall aktiv in der UI zeigen, definieren wir hier schon alle
//  drei vollständig — damit M2.2 (FullClean) und spätere Custom-Presets
//  keinen Refactor brauchen, sondern nur eine weitere UI-Karte einfügen.
//
//  Swift-Konzept: `enum` mit Cases ist in Swift deutlich mächtiger als ein
//  PHP-Konstanten-Set. Enums dürfen Methoden, Computed Properties und
//  sogar Associated Values haben. Hier nutzen wir Computed Properties, um
//  pro Case die passenden Anzeige-Infos (Label, Untertitel, Icon, Dauer)
//  zu liefern. Vorteil: wenn ein neues Preset dazukommt, erzwingt der
//  `switch self`-Compiler-Check, dass wir alle Infos nachziehen —
//  vergessene Fallunterscheidungen fallen sofort auf.
//

import Foundation


enum Preset: String, CaseIterable, Identifiable {

    case quickClean
    case fullClean
    case custom

    /// `Identifiable`-Conformance: SwiftUI's `ForEach` braucht eine eindeutige
    /// ID pro Element. Unser Raw-String ist per Definition eindeutig.
    var id: String { rawValue }

    /// Anzeige-Label (lokalisierbar via String-Catalog).
    var displayName: String {
        switch self {
        case .quickClean: String(localized: "Schnellreinigung")
        case .fullClean:  String(localized: "Rundum-Pflege")
        case .custom:     String(localized: "Eigenes Profil")
        }
    }

    /// Kurze Beschreibung: was passiert, wie lange.
    var subtitle: String {
        switch self {
        case .quickClean: String(localized: "60 Sekunden · Tastatur + Trackpad")
        case .fullClean:  String(localized: "3 Minuten · Tastatur, Trackpad, Display")
        case .custom:     String(localized: "Phasen selbst zusammenstellen")
        }
    }

    /// Name eines SF-Symbols (Apple's System-Icon-Set, über 5000 Icons).
    /// Verwendung als `Image(systemName: preset.iconName)`.
    var iconName: String {
        switch self {
        case .quickClean: "sparkles"
        case .fullClean:  "wand.and.stars"
        case .custom:     "slider.horizontal.3"
        }
    }

    /// Gesamt-Dauer in Sekunden. Wird in M1.5 vom Timer ausgelesen.
    /// `TimeInterval` ist Swift's Alias für `Double` — Konvention für
    /// Zeit-Werte in Sekunden (mit Subsekunden-Präzision).
    var totalDuration: TimeInterval {
        switch self {
        case .quickClean: 60
        case .fullClean:  180  // 60s Tastatur + 45s Trackpad + 75s Display
        case .custom:     60   // Default, wird in Settings konfigurierbar
        }
    }
}
