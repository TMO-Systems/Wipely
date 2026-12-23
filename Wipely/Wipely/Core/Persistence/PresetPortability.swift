//
//  PresetPortability.swift
//  Wipely › Core › Persistence
//
//  Export + Import für einzelne Presets (Wipely-Modi). JSON-Format,
//  das wir auch für spätere Community-Sharing-Ideen (Reddit-Post,
//  E-Mail-Anhang, GitHub-Gist) weiterverwenden können.
//
//  FORMAT
//  ```json
//  {
//    "wipelyPresetVersion": 1,
//    "name": "Mein Modus",
//    "subtitle": "Kurz-Reinigung Tastatur",
//    "iconName": "drop.fill",
//    "phases": [
//      { "kind": "tastatur", "duration": 60, "order": 0 },
//      { "kind": "trackpad", "duration": 45, "order": 1 }
//    ]
//  }
//  ```
//
//  WARUM NICHT UserPreset DIREKT ENCODEN
//  SwiftData-@Model-Objekte bringen viel Metadata mit (persistentID,
//  Rückreferenzen, SchemaVersions). Unser Mirror-Struct ist schlanker,
//  stabiler im Wire-Format und entkoppelt uns von internen Schema-
//  Änderungen. Ein v1-Export kann auch später noch importiert werden,
//  selbst wenn wir den @Model intern umbauen.
//
//  VERSIONIERUNG
//  `wipelyPresetVersion` als erster Key — falls wir später das Schema
//  ändern (Phasen-Typen erweitern, z.B.), können wir ältere Exports
//  immer noch lesen und migrieren.
//

import Foundation
import SwiftData
import os


enum PresetPortability {

    /// Aktuelle Schema-Version des Export-Formats.
    nonisolated static let currentVersion: Int = 1


    // MARK: - Export

    /// Wandelt einen `UserPreset` in ein JSON-Data-Blob um — fertig zum
    /// Schreiben in eine Datei oder zum Anhängen an eine E-Mail.
    nonisolated static func exportJSON(preset: UserPreset) throws -> Data {
        let export = PresetExport(
            wipelyPresetVersion: currentVersion,
            name: preset.name,
            subtitle: preset.subtitle,
            iconName: preset.iconName,
            phases: preset.sortedPhases.map { phase in
                PhaseExport(
                    kind: phase.kind.rawStringValue,
                    duration: phase.duration,
                    order: phase.order
                )
            }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(export)
    }

    /// Vorschlag für den Dateinamen. Slashes/Doppelpunkte im Preset-Namen
    /// werden durch Unterstriche ersetzt, damit der Name auf jedem
    /// Dateisystem sicher ist.
    nonisolated static func suggestedFilename(for preset: UserPreset) -> String {
        let safeName = preset.name
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .replacingOccurrences(of: "\\", with: "_")
            .trimmingCharacters(in: .whitespaces)
        let base = safeName.isEmpty ? "wipely-preset" : "wipely-\(safeName.lowercased())"
        return "\(base).json"
    }


    // MARK: - Import

    /// Liest ein JSON-Data-Blob und erstellt daraus einen `UserPreset`
    /// + die zugehörigen `UserPhaseStep`-Objekte im übergebenen Context.
    /// Der neue Preset ist IMMER ein User-Preset (isBuiltIn = false) —
    /// selbst wenn die JSON-Datei ursprünglich aus einem Built-In
    /// exportiert wurde, soll der Import als eigener Modus landen.
    ///
    /// - Parameter data: Raw JSON Bytes.
    /// - Parameter context: Ziel-ModelContext. Der Caller ist für
    ///   `context.save()` verantwortlich (damit Fehler sichtbar werden
    ///   und die UI den Save in ihren eigenen Error-Pfad integrieren kann).
    /// - Parameter nextSortOrder: Wohin der neue Preset in der Reihenfolge
    ///   einsortiert werden soll.
    /// - Returns: Der frisch angelegte (noch nicht gespeicherte) Preset.
    /// Größtes akzeptiertes Preset-File. 1 MB ist großzügig für ein
    /// einzelnes Preset (selbst mit 50 Phasen + langen Custom-Namen
    /// kommt man nicht annähernd dahin) und blockt gleichzeitig
    /// pathologisch große JSON-Eingaben.
    private static let maxImportBytes: Int = 1 * 1024 * 1024

    /// Maximale Zeichenlänge pro String-Feld. Größere Werte werden
    /// defensiv gekappt statt zu werfen — soft-Fail bevorzugt für
    /// User-Import, weil sonst ein gut gemeinter Tipp-Fehler den
    /// ganzen Import unbrauchbar machen würde.
    private static let maxStringLength: Int = 1000

    private static func clampString(_ s: String) -> String {
        s.count > maxStringLength ? String(s.prefix(maxStringLength)) : s
    }

    @MainActor
    static func importJSON(
        data: Data,
        into context: ModelContext,
        nextSortOrder: Int
    ) throws -> UserPreset {
        guard data.count <= maxImportBytes else {
            throw ImportError.unsupportedVersion(-1)  // wiederverwendetes Error-Case, Message reicht
        }

        let decoder = JSONDecoder()
        let imported = try decoder.decode(PresetExport.self, from: data)

        guard imported.wipelyPresetVersion <= currentVersion else {
            throw ImportError.unsupportedVersion(imported.wipelyPresetVersion)
        }
        guard !imported.phases.isEmpty else {
            throw ImportError.noPhases
        }
        // Defensiv: ungewöhnlich viele Phasen → Datei ist vermutlich
        // manipuliert. 100 Phasen pro Preset ist mehr als jeder echte
        // User je braucht (UI-Stepper-Range 5-600 s → max 10 h Reinigung
        // mit 100 Phasen).
        guard imported.phases.count <= 100 else {
            throw ImportError.noPhases
        }

        let name = clampString(imported.name)
        let preset = UserPreset(
            name: name.isEmpty ? String(localized: "Importierter Modus") : name,
            subtitle: clampString(imported.subtitle),
            iconName: clampString(imported.iconName).isEmpty ? "drop.fill" : clampString(imported.iconName),
            isBuiltIn: false,  // immer User-Preset, egal woher
            sortOrder: nextSortOrder,
            builtInKey: nil
        )
        context.insert(preset)

        for (index, phaseExport) in imported.phases.enumerated() {
            guard let kind = Phase(rawStringValue: phaseExport.kind) else {
                WipelyLogger.persistence.notice(
                    "Import: unbekannter Phase-Kind \(phaseExport.kind, privacy: .public) — übersprungen"
                )
                continue
            }
            let phase = UserPhaseStep(
                kind: kind,
                duration: max(5, min(600, phaseExport.duration)),  // auf Stepper-Range clampen
                order: phaseExport.order >= 0 ? phaseExport.order : index
            )
            context.insert(phase)
            phase.preset = preset
        }

        WipelyLogger.persistence.info(
            "Preset importiert: \(preset.name, privacy: .public), \(preset.phases?.count ?? 0, privacy: .public) Phasen"
        )

        return preset
    }


    // MARK: - Fehler

    enum ImportError: LocalizedError {
        case unsupportedVersion(Int)
        case noPhases
        case fileReadFailed

        var errorDescription: String? {
            switch self {
            case .unsupportedVersion(let v):
                return String(localized: "Diese Datei wurde von einer neueren Wipely-Version erstellt (Schema v\(v)). Bitte aktualisiere Wipely.")
            case .noPhases:
                return String(localized: "Der importierte Modus enthält keine Phasen und kann nicht angelegt werden.")
            case .fileReadFailed:
                return String(localized: "Die Datei konnte nicht gelesen werden.")
            }
        }
    }


    // MARK: - Wire-Format

    /// Mirror-Struct für den Preset selbst. Wir halten das schlank und
    /// Schema-stabil: keine SwiftData-Abhängigkeiten, nur Codable.
    /// `Sendable` + explizit keine Actor-Isolation, damit der Encoder
    /// aus nonisolated-Exportfunktionen heraus laufen kann.
    nonisolated private struct PresetExport: Codable, Sendable {
        let wipelyPresetVersion: Int
        let name: String
        let subtitle: String
        let iconName: String
        let phases: [PhaseExport]
    }

    /// Phase als flaches Struct. `kind` als Raw-String, damit wir später
    /// neue Phase-Typen (z.B. „webcam") hinzufügen können, ohne alte
    /// Exports zu brechen.
    nonisolated private struct PhaseExport: Codable, Sendable {
        let kind: String
        let duration: TimeInterval
        let order: Int
    }
}
