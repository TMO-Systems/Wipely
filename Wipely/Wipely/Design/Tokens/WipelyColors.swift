//
//  WipelyColors.swift
//  Wipely › Design › Tokens
//
//  Zentrale Farb-Konstanten für die Wipely-UI.
//
//  Swift-Pattern: Ein `enum` OHNE cases ist in Swift der idiomatische Weg,
//  einen Namespace für Konstanten zu bauen. Ein Enum ohne Cases ist
//  nicht instanziierbar — niemand kann versehentlich `WipelyColors()` aufrufen.
//  Vergleichbar mit einer `abstract final class` in PHP mit nur statischen
//  Membern, aber schlanker.
//
//  Analogie zu CSS: wie CSS Custom Properties
//  (:root { --mint: #5EC8B8 }), nur typsicher und vom Compiler geprüft.
//
//  Farbwerte kommen aus dem Asset Catalog (Assets.xcassets → Color Sets).
//  Vorteil: automatische Light/Dark-Mode-Adaption ohne Code-Änderung.
//  `overlayBlack` ist bewusst System-Schwarz — keine Adaption, Display-Modus
//  muss unabhängig vom Appearance pechschwarz sein.
//
//  KONTRAST-BUDGET (WCAG 2.2 AAA)
//  Stand AAA-Upgrade — alle Werte gegen Light-Hintergrund Weiß/~#FAFAFA
//  und Dark-Hintergrund ~#1E1E1E gemessen. WCAG 2.2 AAA verlangt 7:1
//  für normalen Text, 4.5:1 für großen Text (≥ 18 pt oder 14 pt bold),
//  3:1 für Non-Text-UI-Komponenten.
//
//    - mint (Light #165D54)    auf Weiß:          ~7.5:1  → AAA ✅
//    - mint (Light)            mit Weiß-Text:     ~7.5:1  → AAA ✅ (Buttons)
//    - mint (Dark  #6FD5C6)    auf Dark-Grau:     ~9.4:1  → AAA ✅
//    - warmGray (Light #4A4644) auf Weiß:         ~8.8:1  → AAA ✅
//    - warmGray (Dark #CCC5C2)  auf Dark-Grau:    ~9.9:1  → AAA ✅
//
//  Der Light-Mode-Mint ist bewusst ein dunkles Türkis — früheres
//  helles Mint (#5EC8B8) scheiterte an Text-Kontrasten (nur ~2:1 mit
//  weißem Text). Die Dark-Mode-Mint-Variante bleibt frisch, weil sie
//  gegen dunklen Hintergrund sitzt. Dadurch wirkt die App im Dark Mode
//  spielerischer und im Light Mode ernster — ist so gewollt und
//  konsistent mit macOS-Accent-Color-Philosophie.
//

import SwiftUI

enum WipelyColors {

    // Asset-Namen mit `wipely`-Prefix: verhindert Kollisionen mit
    // SwiftUI-System-Farben (`Color.mint` existiert bereits in SwiftUI).
    // Xcode 15+ generiert automatisch Swift-Symbole aus Asset-Namen —
    // ohne Prefix würde `Color.mint` mehrdeutig. Die nach außen sichtbare
    // API (WipelyColors.mint) bleibt aber gleich.

    /// Primärfarbe — Dark-Türkis im Light Mode, frisches Mint im Dark Mode.
    /// Verwendung: Start-Button-Tint, Phase-Indikatoren, Akzente im Haupt-UI.
    /// Light: #165D54 · Dark: #6FD5C6 (beide AAA-konform auf ihrem Untergrund)
    static let mint = Color("wipelyMint", bundle: .main)

    /// Sekundärfarbe — warmer, kontraststarker Graustich.
    /// Verwendung: Labels, deaktivierte States, Subtext.
    /// Light: #4A4644 · Dark: #CCC5C2 (beide AAA-konform)
    static let warmGray = Color("wipelyWarmGray", bundle: .main)

    /// Display-Reinigungs-Modus: pechschwarz, unabhängig vom System-Appearance.
    /// Kein Asset nötig — nutzt die System-Farbe direkt.
    static let overlayBlack = Color.black
}
