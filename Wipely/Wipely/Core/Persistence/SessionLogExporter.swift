//
//  SessionLogExporter.swift
//  Wipely › Core › Persistence
//
//  Serialisiert den Reinigungs-Log (CleaningSession-Array) in CSV oder
//  JSON — für den „Session-Log exportieren…"-Button in Settings.
//
//  WARUM REINES SERIALISIEREN HIER
//  Keine UI, keine File-IO, kein SwiftData — das Struct nimmt das Array
//  entgegen und gibt einen `String` / `Data` zurück. Dadurch vollständig
//  unit-testbar ohne SaveDialog und ohne Schreib-Rechte.
//
//  CSV-FORMAT
//  UTF-8, LF-Zeilenende (macOS-Standard), keine BOM. Header:
//
//      Datum,Modus,Dauer (Sekunden),Abgeschlossen
//
//  Feld-Werte werden nur dann in Anführungszeichen gesetzt, wenn sie
//  selbst ein `,`, `"`, `\n` oder `\r` enthalten. Bestehende Anführungs-
//  zeichen werden verdoppelt — RFC 4180.
//
//  JSON-FORMAT
//  Pretty-printed (2er-Einrückung, newline-separated keys). Jede Session
//  ein Objekt mit `date` (ISO-8601 mit Zeitzone), `mode`, `durationSeconds`
//  (Int, abgerundet), `completed` (Bool).
//

import Foundation


enum SessionLogExporter {

    // MARK: - Datei-Format

    enum Format: String, CaseIterable, Sendable {
        case csv
        case json

        nonisolated var fileExtension: String { rawValue }

        nonisolated var mimeType: String {
            switch self {
            case .csv:  return "text/csv"
            case .json: return "application/json"
            }
        }
    }


    // MARK: - Vorschlags-Dateiname

    /// Schlägt einen Dateinamen mit heutigem Datum vor, z.B.
    /// `wipely-sessions-2026-04-17.csv`. Der User kann im Save-Panel
    /// überschreiben, aber der Default soll sprechend sein.
    nonisolated static func suggestedFilename(format: Format, today: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        return "wipely-sessions-\(formatter.string(from: today)).\(format.fileExtension)"
    }


    // MARK: - CSV

    /// Baut eine CSV-Repräsentation der Session-Liste. Zeilen in der
    /// Reihenfolge des Arrays — Caller darf vorher nach `startedAt`
    /// sortieren, falls gewünscht.
    nonisolated static func exportCSV(_ sessions: [CleaningSession]) -> String {
        var lines: [String] = []
        lines.append(csvRow("Datum", "Modus", "Dauer (Sekunden)", "Abgeschlossen"))

        let dateFormatter = ISO8601DateFormatter()
        dateFormatter.formatOptions = [.withInternetDateTime]

        for session in sessions {
            let date = dateFormatter.string(from: session.startedAt)
            let duration = String(Int(session.duration.rounded()))
            let completed = session.completed ? "ja" : "nein"
            lines.append(csvRow(date, session.preset, duration, completed))
        }

        return lines.joined(separator: "\n") + "\n"
    }

    /// Hilfsfunktion: baut eine CSV-Zeile und escaped bei Bedarf.
    nonisolated private static func csvRow(_ fields: String...) -> String {
        fields.map { Self.escapeCSVField($0) }.joined(separator: ",")
    }

    /// RFC 4180: Anführungszeichen nur bei Bedarf, bestehende `"` verdoppeln.
    nonisolated private static func escapeCSVField(_ field: String) -> String {
        let needsQuoting = field.contains(",")
            || field.contains("\"")
            || field.contains("\n")
            || field.contains("\r")

        guard needsQuoting else { return field }

        let escaped = field.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }


    // MARK: - JSON

    /// Baut die JSON-Repräsentation. Nutzt `JSONEncoder` mit
    /// ISO-8601-Date-Strategie und Pretty-Print.
    nonisolated static func exportJSON(_ sessions: [CleaningSession]) throws -> Data {
        let rows = sessions.map { s in
            ExportRow(
                date: s.startedAt,
                mode: s.preset,
                durationSeconds: Int(s.duration.rounded()),
                completed: s.completed
            )
        }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(rows)
    }


    // MARK: - Private

    /// Einfaches Codable-Mirror-Struct für JSON-Export. Bewusst nicht
    /// `CleaningSession` direkt encoden — das würde SwiftData-Metadaten
    /// mitschleppen und den Export unnötig kompliziert machen.
    private struct ExportRow: Codable {
        let date: Date
        let mode: String
        let durationSeconds: Int
        let completed: Bool
    }
}
