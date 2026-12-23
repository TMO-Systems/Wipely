//
//  WipelySpacing.swift
//  Wipely › Design › Tokens
//
//  Zentrale Abstand-Konstanten für konsistente Paddings, Margins und Gaps.
//
//  Vier Stufen auf einem 8er-Raster — bewährter Apple-Designstandard.
//  Dadurch wirken Abstände im ganzen UI „stimmig", statt dass jede View
//  selbst Zahlen wie 7, 13, 17 erfindet.
//
//  `CGFloat` ist Apples Standard-Typ für grafische Maße. Anders als `Int`
//  erlaubt er Subpixel-Werte (z.B. 0.5pt für haarfeine Linien auf
//  Retina-Displays). In PHP wäre das `float`, hier typsicher vom Compiler
//  geprüft.
//

import CoreGraphics

enum WipelySpacing {

    /// Eng: 8pt — zwischen eng verwandten Elementen (z.B. Icon + Label).
    static let s: CGFloat = 8

    /// Standard: 16pt — Padding innen, Abstand zwischen Gruppen.
    static let m: CGFloat = 16

    /// Großzügig: 24pt — Sektions-Trennung, Kopfbereiche.
    static let l: CGFloat = 24

    /// Sehr großzügig: 48pt — Luftige Paddings um Haupt-Buttons, Hero-Bereiche.
    static let xl: CGFloat = 48
}
