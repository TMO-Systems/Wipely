//
//  AppearanceMode.swift
//  Wipely › Core › Appearance
//
//  User-Override für Hell/Dunkel-Modus der App. Unabhängig von der macOS-
//  System-Einstellung. Aktuell drei Optionen (System/Hell/Dunkel) — das
//  Enum ist aber so strukturiert, dass später weitere Themes (z.B.
//  "Ocean", "Forest") als eigene Cases dazukommen können, ohne die
//  Call-Sites neu zu bauen.
//
//  WARUM ENUM STATT PROTOCOL
//  Ein Enum mit `CaseIterable` liefert uns drei Dinge kostenlos:
//    1. Die Picker-Optionen (ForEach über allCases)
//    2. Exhaustive-Check im Swift-Compiler — wenn später ein neuer Case
//       dazukommt, meckert Xcode an jeder Stelle, wo wir über den Modus
//       switchen. Das verhindert Bugs durch vergessene Fälle.
//    3. Stabiler `rawValue` für die UserDefaults-Persistierung.
//
//  AAA-CHECK (WCAG 2.2 Contrast Enhanced)
//  Hell/Dunkel sind beide bereits abgedeckt durch die WipelyColors-Palette
//  (Mint auf Weiß 7.5:1, Mint auf Dunkel 9.4:1, warmGray beidseitig > 8:1).
//  Wenn wir später Ocean oder Forest hinzufügen, MUSS für jede neue
//  Farb-Variante der Kontrast nachgeprüft und in WipelyColors dokumentiert
//  werden — sonst verlieren wir das AAA-Siegel.
//

import SwiftUI


enum AppearanceMode: String, CaseIterable, Identifiable, Sendable {

    /// Folgt der macOS-Einstellung „Automatisch / Hell / Dunkel".
    /// Default für Neuinstallationen.
    case system

    /// Erzwingt Hell-Modus unabhängig vom System.
    case light

    /// Erzwingt Dunkel-Modus unabhängig vom System.
    case dark

    // MARK: Identifiable

    var id: String { rawValue }


    // MARK: Anzeige

    /// Sprechender Name für den Picker. Lokalisierbar.
    var displayName: String {
        switch self {
        case .system: return String(localized: "System")
        case .light:  return String(localized: "Hell")
        case .dark:   return String(localized: "Dunkel")
        }
    }

    /// SF-Symbol für die Picker-Karte im Onboarding.
    var iconName: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light:  return "sun.max.fill"
        case .dark:   return "moon.fill"
        }
    }

    /// Kurze Beschreibung für den Onboarding-Picker.
    var subtitle: String {
        switch self {
        case .system: return String(localized: "Folgt deinem Mac")
        case .light:  return String(localized: "Immer hell")
        case .dark:   return String(localized: "Immer dunkel")
        }
    }


    // MARK: SwiftUI-Bridge

    /// Wert für SwiftUI's `.preferredColorScheme(_:)`-Modifier.
    /// `nil` bedeutet „keine Präferenz" — SwiftUI folgt dann der
    /// System-Einstellung.
    var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light:  return .light
        case .dark:   return .dark
        }
    }
}
