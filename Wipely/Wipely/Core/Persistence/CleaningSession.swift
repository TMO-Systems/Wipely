//
//  CleaningSession.swift
//  Wipely › Core › Persistence
//
//  SwiftData-Model für eine einzelne Reinigungs-Session. Wird bei jedem
//  erfolgreichen (oder abgebrochenen) Cleaning-Flow persistiert und bildet
//  die Grundlage für:
//    - Abschluss-Moment (M3.4): "Gereinigt. Session N."
//    - Jahresrückblick (M3.5): Statistiken über alle Sessions
//
//  SWIFTDATA
//  `@Model` ist SwiftData's Pendant zu Core Data's NSManagedObject, aber
//  mit Swift-Native Type-Safety und ohne .xcdatamodeld-Files. Analogie zu
//  Laravel's Eloquent: eine einzelne Klasse, die Schema + Datenzugriff
//  beschreibt. Der Compiler generiert automatisch den SQL-Mapping-Code.
//
//  SCHEMA (bewusst minimal für MVP):
//    - id         — UUID, Primär-Schlüssel
//    - startedAt  — Start-Zeitpunkt der Reinigung
//    - duration   — effektiv gelaufene Sekunden (nicht Preset-Total!)
//    - preset     — Raw-String des Preset-Enums ("quickClean" etc.)
//    - completed  — true bei Timer-End, false bei vorzeitigem Abbruch
//
//  Erweiterungen kommen erst in Post-MVP: phaseBreakdown (für FullClean),
//  skipsUsed, unlockMethod. Schema-Migration ist mit SwiftData machbar,
//  aber Design-freeze jetzt macht M3.5 einfacher.
//

import Foundation
import SwiftData


/// CloudKit-kompatibel: jede Property hat einen Default-Wert. SwiftData
/// + CloudKit verlangt das, damit beim Sync Konflikte aufgelöst werden
/// können, wenn ein anderes Gerät einen Datensatz mit fehlenden Feldern
/// schickt (CloudKit garantiert keine Schema-Vollständigkeit).
///
/// **Deterministische Defaults:** Wir nutzen `Date.distantPast` statt
/// `Date()` und feste UUID-Stringeinträge, weil SwiftData zur Schema-
/// Generierung die Defaults auswerten muss — `Date()` würde bei jedem
/// Container-Build einen neuen Wert erzeugen, was als „schema drift"
/// gewertet werden kann und die Container-Initialisierung unter
/// macOS 26 mit `loadIssueModelContainer` brechen lässt.
@Model
final class CleaningSession {

    var id: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    var startedAt: Date = Date.distantPast
    var duration: TimeInterval = 0
    var preset: String = ""
    var completed: Bool = false

    init(
        id: UUID = UUID(),
        startedAt: Date,
        duration: TimeInterval,
        preset: String,
        completed: Bool
    ) {
        self.id = id
        self.startedAt = startedAt
        self.duration = duration
        self.preset = preset
        self.completed = completed
    }
}
