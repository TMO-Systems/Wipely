//
//  WipelyTextStyle.swift
//  Wipely › Design › Tokens
//
//  Zentrale Text-Layout-Modifier für AAA-konforme Body-Texte.
//
//  WCAG 2.2 AAA — 1.4.8 Visual Presentation verlangt u.a.:
//    - Zeilenabstand mindestens 1.5x der Schriftgröße
//    - Absatz-Abstand mindestens 1.5x des Zeilenabstands
//    - Text nicht als Blocksatz gerendert (bei uns per Default `.leading`)
//    - Maximale Zeilenbreite ~80 Zeichen
//
//  APPLE-PATTERN
//  SwiftUI's `.lineSpacing(_:)` definiert den ZUSÄTZLICHEN Abstand über
//  der Standard-Höhe. Für „1.5x line-height" geben wir ungefähr 50 % der
//  Font-Höhe dazu — etwa 6-8 pt bei Body-Fonts.
//
//  VERWENDUNG
//      Text(langerBodyText).wipelyReadableBody()
//
//  Nicht pauschal auf ALLE Text-Views anwenden — Headlines, Buttons und
//  einzeilige Labels würden durch extra Line-Spacing nur aufgebläht.
//  Gedacht für Prosa-Blöcke: Onboarding-Steps, Settings-Footer, Confirm-
//  Dialog-Messages, Accessibility-Statement.
//

import SwiftUI


extension View {

    /// AAA-konformer Body-Text-Modifier. Setzt Line-Spacing auf ≥ 1.5x
    /// Font-Höhe (via zusätzlichem Spacing) und beschränkt die Zeilen-
    /// breite auf ~80 Zeichen (560 pt @ Body-Size). Multi-line-Text
    /// rendert linksbündig (kein Blocksatz).
    func wipelyReadableBody() -> some View {
        self
            .lineSpacing(6)
            .frame(maxWidth: 560, alignment: .leading)
            .multilineTextAlignment(.leading)
    }
}
