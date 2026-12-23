//
//  SessionLogExporterTests.swift
//  WipelyTests
//
//  Tests für die CSV/JSON-Serialisierung des Reinigungs-Logs. Arbeitet
//  rein auf CleaningSession-Instanzen (ohne SwiftData-Context), weil der
//  Exporter keine Persistenz-Kopplung hat.
//

import Testing
import Foundation
@testable import Wipely


@Suite("SessionLogExporter — Serialisierung")
struct SessionLogExporterTests {

    private func utcDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        var c = DateComponents()
        c.year = year; c.month = month; c.day = day; c.hour = hour
        return cal.date(from: c)!
    }

    // MARK: CSV

    @Test("Leeres Array → nur Header-Zeile")
    func csvEmpty() {
        let csv = SessionLogExporter.exportCSV([])
        #expect(csv == "Datum,Modus,Dauer (Sekunden),Abgeschlossen\n")
    }

    @Test("CSV enthält Header + eine Zeile pro Session")
    func csvBasic() {
        let sessions = [
            CleaningSession(startedAt: utcDate(2026, 4, 17), duration: 60, preset: "Schnellreinigung", completed: true),
            CleaningSession(startedAt: utcDate(2026, 4, 17, 14), duration: 178, preset: "Rundum-Pflege", completed: false),
        ]
        let csv = SessionLogExporter.exportCSV(sessions)
        let lines = csv.split(separator: "\n")

        #expect(lines.count == 3)  // 1 Header + 2 Daten
        #expect(lines[0] == "Datum,Modus,Dauer (Sekunden),Abgeschlossen")
        #expect(lines[1].contains("Schnellreinigung"))
        #expect(lines[1].contains("60"))
        #expect(lines[1].contains("ja"))
        #expect(lines[2].contains("Rundum-Pflege"))
        #expect(lines[2].contains("178"))
        #expect(lines[2].contains("nein"))
    }

    @Test("CSV escaped Kommas und Anführungszeichen im Preset-Namen")
    func csvEscaping() {
        let sessions = [
            CleaningSession(startedAt: utcDate(2026, 4, 17), duration: 60, preset: "Mein, Modus", completed: true),
            CleaningSession(startedAt: utcDate(2026, 4, 18), duration: 60, preset: "Mit \"Anführung\"", completed: true),
        ]
        let csv = SessionLogExporter.exportCSV(sessions)

        #expect(csv.contains("\"Mein, Modus\""), "Komma muss gequotet werden")
        #expect(csv.contains("\"Mit \"\"Anführung\"\"\""), "Anführungszeichen müssen verdoppelt + gequotet werden")
    }

    @Test("CSV nutzt ISO-8601 Datum")
    func csvIsoDate() {
        let sessions = [
            CleaningSession(startedAt: utcDate(2026, 4, 17, 12), duration: 60, preset: "X", completed: true),
        ]
        let csv = SessionLogExporter.exportCSV(sessions)
        // Datum am Anfang der zweiten Zeile
        let dataLine = csv.split(separator: "\n")[1]
        #expect(dataLine.hasPrefix("2026-04-17T"))
    }


    // MARK: JSON

    @Test("JSON-Export dekodierbar und enthält alle Felder")
    func jsonRoundtrip() throws {
        let sessions = [
            CleaningSession(startedAt: utcDate(2026, 4, 17), duration: 60, preset: "Schnellreinigung", completed: true),
        ]
        let data = try SessionLogExporter.exportJSON(sessions)
        let json = try JSONSerialization.jsonObject(with: data) as? [[String: Any]]

        #expect(json?.count == 1)
        let row = json?.first
        #expect(row?["mode"] as? String == "Schnellreinigung")
        #expect(row?["durationSeconds"] as? Int == 60)
        #expect(row?["completed"] as? Bool == true)
        #expect(row?["date"] is String)  // ISO-8601 string
    }

    @Test("Leeres Array → valid leeres JSON-Array")
    func jsonEmpty() throws {
        let data = try SessionLogExporter.exportJSON([])
        let json = try JSONSerialization.jsonObject(with: data) as? [Any]
        #expect(json?.isEmpty == true)
    }


    // MARK: Dateiname

    @Test("Vorschlags-Dateiname hat Format + Datum")
    func suggestedFilename() {
        let date = utcDate(2026, 4, 17)
        let csv = SessionLogExporter.suggestedFilename(format: .csv, today: date)
        let json = SessionLogExporter.suggestedFilename(format: .json, today: date)

        #expect(csv.hasPrefix("wipely-sessions-"))
        #expect(csv.hasSuffix(".csv"))
        #expect(json.hasSuffix(".json"))
        // Datum ist im Namen (±1 Tag wegen Zeitzone ok — wir prüfen 2026-04 Präfix)
        #expect(csv.contains("2026-04-1"))
    }
}
