//
//  Theme.swift
//  Wipely › Core › Appearance
//
//  Farb-Themes der App. Der Theme steuert ausschließlich die Akzentfarbe
//  (Start-Buttons, Logo-Ausleuchtung, Icon-Tönungen, Phase-Indikatoren).
//  Hell/Dunkel-Umschaltung bleibt getrennt in `AppearanceMode` — Themes
//  und ColorSchemes sind zwei unabhängige Dimensionen, wie in großen
//  Design-Systemen üblich.
//
//  AAA-KONFORMITÄT
//  Jedes Theme hat ColorSet-Werte mit expliziter Light- und Dark-
//  Variante, die gegen Weiß bzw. Schwarz jeweils einen Kontrast von
//  ≥ 7:1 liefern. Siehe die Kontrast-Tabelle in WipelyColors.swift.
//  Wenn später ein neues Theme dazukommt, MUSS es diese Anforderung
//  erfüllen — sonst brechen wir unser AAA-Versprechen aus Settings.
//

import SwiftUI


enum Theme: String, CaseIterable, Identifiable, Sendable {

    /// Default: frisches Mint — die Original-Marke von Wipely.
    case mint

    /// Ocean: tiefes Navy im Light-Mode, Himmelblau im Dark-Mode.
    /// Passt thematisch zu „Reinigung" + „Klarheit".
    case ocean

    /// Forest: tiefes Tannengrün / helles Salbei. Erdig, beruhigend,
    /// für Nutzer, die's natürlich-warm mögen.
    case forest

    /// Sunset: Terrakotta / Pfirsich. Warmer Akzent, kontrastreich,
    /// für Nutzer mit Faible für gemütliche Abendlicht-Stimmung.
    case sunset

    /// Lavender: tiefes Violett / sanftes Lila. Ruhig, charakterstark,
    /// zwischen Mint und Ocean das „neutrale Bunte".
    case lavender


    var id: String { rawValue }


    // MARK: Anzeige

    var displayName: String {
        switch self {
        case .mint:     return String(localized: "Mint")
        case .ocean:    return String(localized: "Ocean")
        case .forest:   return String(localized: "Forest")
        case .sunset:   return String(localized: "Sunset")
        case .lavender: return String(localized: "Lavender")
        }
    }

    var iconName: String {
        switch self {
        case .mint:     return "leaf.fill"
        case .ocean:    return "drop.fill"
        case .forest:   return "tree.fill"
        case .sunset:   return "sun.horizon.fill"
        case .lavender: return "moon.stars.fill"
        }
    }

    var tagline: String {
        switch self {
        case .mint:     return String(localized: "Frisch und klar")
        case .ocean:    return String(localized: "Tief und ruhig")
        case .forest:   return String(localized: "Erdig und warm")
        case .sunset:   return String(localized: "Abendlicht und Geborgenheit")
        case .lavender: return String(localized: "Sanft und charakterstark")
        }
    }


    // MARK: Color-Lookup

    /// Liefert die Accent-Color des Themes als SwiftUI-`Color`. Die
    /// Farben kommen aus den `wipely<Theme>`-ColorSets im Asset Catalog,
    /// die jeweils Light- und Dark-Varianten haben — beide jeweils ≥7:1
    /// Kontrast gegen Weiß bzw. Schwarz (WCAG 2.2 AAA).
    var accentColor: Color {
        switch self {
        case .mint:     return Color("wipelyMint", bundle: .main)
        case .ocean:    return Color("wipelyOcean", bundle: .main)
        case .forest:   return Color("wipelyForest", bundle: .main)
        case .sunset:   return Color("wipelySunset", bundle: .main)
        case .lavender: return Color("wipelyLavender", bundle: .main)
        }
    }
}


// MARK: - Environment-Key

/// Environment-Key für die aktive Accent-Color. Views lesen das statt
/// `WipelyColors.mint` hardzucoden, damit Theme-Switches live greifen.
private struct WipelyAccentKey: EnvironmentKey {
    static let defaultValue: Color = Color("wipelyMint", bundle: .main)
}


extension EnvironmentValues {
    /// Aktive Accent-Color der App. Wird in `WipelyApp` pro Scene
    /// auf Basis des User-gewählten `Theme` gesetzt.
    var wipelyAccent: Color {
        get { self[WipelyAccentKey.self] }
        set { self[WipelyAccentKey.self] = newValue }
    }
}


extension View {
    /// Setzt die App-weite Accent-Color im Environment für alle
    /// untergeordneten Views. Aufrufen einmal pro Scene in WipelyApp.
    func wipelyTheme(_ theme: Theme) -> some View {
        self.environment(\.wipelyAccent, theme.accentColor)
    }
}
