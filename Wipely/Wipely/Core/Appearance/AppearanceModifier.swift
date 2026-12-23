//
//  AppearanceModifier.swift
//  Wipely › Core › Appearance
//
//  Gemeinsamer ViewModifier, der den User-gewählten `AppearanceMode` auf
//  eine View anwendet. Wird auf allen Top-Level-Scenes aufgerufen —
//  SwiftUI-Scenes teilen keine Environment-Werte automatisch, wer also
//  überall dasselbe Verhalten möchte, muss es pro Scene applyen.
//
//  TECHNISCHE PRÄMISSE
//  `SwiftUI.View.preferredColorScheme(_:)` akzeptiert ein `Optional<ColorScheme>`:
//    - `nil`  → keine Präferenz; SwiftUI folgt macOS
//    - `.light` / `.dark` → überschreibt
//  Unser `AppearanceMode.preferredColorScheme` liefert genau das, ohne dass
//  der Call-Site das mapping selbst bauen muss.
//

import SwiftUI


struct AppearanceModeModifier: ViewModifier {
    let mode: AppearanceMode

    func body(content: Content) -> some View {
        // Wir rufen hier bewusst KEIN `.preferredColorScheme(...)` auf.
        //
        // Grund: SwiftUI's ColorScheme-Override cached in bestimmten
        // Szenarien die im alten Mode aufgelösten Text-Farben —
        // insbesondere beim Wechsel Hell → System (dunkel). Der
        // Hintergrund wechselt korrekt, aber Texte bleiben in der
        // Light-Farbe bis zum nächsten View-Redraw.
        //
        // Stattdessen setzt `AppSettings.applyAppearanceToNSApp()` per
        // `NSApp.appearance = NSAppearance(named: .aqua/.darkAqua)` das
        // AppKit-globale Appearance. SwiftUI-Views lesen davon sauber
        // und räumen ihre Farb-Caches synchron. Dieser Modifier bleibt
        // als No-op, um die `.wipelyAppearance(...)`-API in den Scenes
        // nicht zu brechen — perspektivisch könnten wir sie komplett
        // entfernen.
        content
    }
}


extension View {
    /// Convenience — `content.wipelyAppearance(settings.appearanceMode)`
    /// liest eleganter als `content.modifier(AppearanceModeModifier(mode: ...))`.
    func wipelyAppearance(_ mode: AppearanceMode) -> some View {
        modifier(AppearanceModeModifier(mode: mode))
    }
}
