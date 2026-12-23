//
//  UserPreset.swift
//  Wipely › Core › Persistence
//
//  SwiftData-Modelle für den Preset-Editor (aus Phase 5 hochgezogen, weil
//  der Freundeskreis-Beta mehr Feedback-Wert hat, wenn eigene Modi
//  möglich sind).
//
//  DATENMODELL
//    UserPreset       — Name, Subtitle, Icon, isBuiltIn-Flag, Reihenfolge
//      └── phases     — 1+ UserPhaseStep (sortiert nach `order`)
//    UserPhaseStep    — kind (Enum-Raw), duration, order
//
//  BUILT-IN-PRESETS
//  Beim ersten App-Start sät `PresetSeeder` zwei Built-Ins:
//    - „Schnellreinigung" (1 Phase, tastatur, 60 s)
//    - „Rundum-Pflege"    (3 Phasen: tastatur 60 s, trackpad 45 s, display 75 s)
//  Built-Ins haben `isBuiltIn == true` — sie können editiert werden (der
//  User ist Herr seiner Modi), aber nicht gelöscht. Ein Reset-Button stellt
//  die Original-Werte wieder her.
//
//  KIND-STORAGE
//  `kindRaw: String` statt `kind: Phase` direkt, weil SwiftData-Enums in
//  Schemas rumzicken können. Die `kind`-Computed-Property bietet trotzdem
//  typsicheren Zugriff. Raw-Werte: "tastatur", "trackpad", "display".
//

import Foundation
import SwiftData


/// CloudKit-kompatibel: jede Property hat einen deterministischen
/// Default-Wert (siehe `CleaningSession`-Doc für die Begründung).
@Model
final class UserPreset {

    /// Stabile ID, damit wir auch nach Edit-Roundtrips eindeutig referenzieren.
    var id: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    /// Anzeige-Name im Hauptfenster und in der Settings-Liste.
    var name: String = ""

    /// Kurze Beschreibung unter dem Namen (z.B. „60 Sekunden · Tastatur").
    var subtitle: String = ""

    /// SF-Symbol-Name für die Preset-Karte.
    var iconName: String = "sparkles"

    /// Built-In = nicht löschbar, aber editier- + rücksetzbar. User-Presets
    /// (`isBuiltIn == false`) können frei gelöscht werden.
    var isBuiltIn: Bool = false

    /// Sortier-Index im Hauptfenster. Kleine Zahlen zuerst.
    var sortOrder: Int = 0

    /// Optional: Built-In-Identifier, damit `PresetSeeder` bei App-Updates
    /// die vorhandenen Built-Ins wiedererkennt (nicht doppelt säen) und
    /// „Reset to Default" weiß, welche Ursprungs-Werte einzusetzen sind.
    /// Nil bei User-erstellten Presets.
    var builtInKey: String?

    /// Phasen-Liste. Beim Lesen NICHT darauf verlassen, dass sie sortiert
    /// ist — immer über `sortedPhases` zugreifen.
    ///
    /// **Optional + Default = `[]`** — CloudKit-Mirroring + SwiftData
    /// auf macOS 26 verlangen für To-Many-Relations einen `Optional`-Typ
    /// (`[T]?`), nicht `[T]`. Der Default `= []` sorgt dafür, dass beim
    /// Lesen praktisch immer ein leeres Array steht, sodass Caller nichts
    /// zu unwrappen haben — wir behandeln nil und [] gleichwertig.
    @Relationship(deleteRule: .cascade, inverse: \UserPhaseStep.preset)
    var phases: [UserPhaseStep]? = []


    init(
        id: UUID = UUID(),
        name: String,
        subtitle: String,
        iconName: String = "sparkles",
        isBuiltIn: Bool = false,
        sortOrder: Int = 0,
        builtInKey: String? = nil,
        phases: [UserPhaseStep] = []
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.iconName = iconName
        self.isBuiltIn = isBuiltIn
        self.sortOrder = sortOrder
        self.builtInKey = builtInKey
        self.phases = phases
    }


    // MARK: Convenience

    /// Nach `order` sortierte Phasen — die einzige korrekte Iterations-
    /// Reihenfolge fürs Laufenlassen. Behandelt nil und [] gleichwertig.
    var sortedPhases: [UserPhaseStep] {
        (phases ?? []).sorted { $0.order < $1.order }
    }

    /// Gesamtdauer aller Phasen summiert.
    var totalDuration: TimeInterval {
        (phases ?? []).reduce(0) { $0 + $1.duration }
    }
}


@Model
final class UserPhaseStep {

    var id: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    /// Raw-Wert des `Phase`-Enums: „tastatur" | „trackpad" | „display".
    var kindRaw: String = "tastatur"

    var duration: TimeInterval = 60

    /// Index innerhalb der Phasen-Liste eines Presets (0-basiert).
    var order: Int = 0

    /// Rück-Referenz auf den Preset; wird von SwiftData automatisch gesetzt.
    var preset: UserPreset?


    init(
        id: UUID = UUID(),
        kind: Phase,
        duration: TimeInterval,
        order: Int
    ) {
        self.id = id
        self.kindRaw = kind.rawStringValue
        self.duration = duration
        self.order = order
    }


    // MARK: Convenience

    /// Typsicherer Zugriff auf `kindRaw` als `Phase`-Enum. Default auf
    /// `.tastatur` bei unbekanntem Raw-String (robuster als crashen, falls
    /// eine spätere Schema-Migration mal unerwartete Werte hinterlässt).
    var kind: Phase {
        get { Phase(rawStringValue: kindRaw) ?? .tastatur }
        set { kindRaw = newValue.rawStringValue }
    }
}


// MARK: - Phase-Raw-String-Bridge

extension Phase {

    /// String-Repräsentation für SwiftData-Persistenz. Getrennt vom Int-
    /// Raw-Value, weil wir aus Lesbarkeit im SQLite-Store und für Export/
    /// Import lieber Strings möchten.
    nonisolated var rawStringValue: String {
        switch self {
        case .tastatur: return "tastatur"
        case .trackpad: return "trackpad"
        case .display:  return "display"
        }
    }

    nonisolated init?(rawStringValue: String) {
        switch rawStringValue {
        case "tastatur": self = .tastatur
        case "trackpad": self = .trackpad
        case "display":  self = .display
        default:         return nil
        }
    }
}
