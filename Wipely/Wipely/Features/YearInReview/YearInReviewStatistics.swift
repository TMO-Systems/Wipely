//
//  YearInReviewStatistics.swift
//  Wipely › Features › YearInReview
//
//  Reine Datenstruktur + Aggregations-Funktion für den Jahresrückblick.
//  Bewusst KEIN @Observable und kein Zugriff auf SwiftData hier —
//  das Struct wird aus einem bereits geladenen `[CleaningSession]`-Array
//  berechnet. Dadurch ist die Logik vollständig unit-testbar ohne
//  SwiftData-Setup.
//
//  ENTSCHEIDUNGEN
//  - Nur `completed == true` fließt in die Stats ein. Ein abgebrochenes
//    Ritual ist kein abgeschlossenes Ritual und würde den Durchschnitt
//    + die „meiste Zeit"-Zahl verzerren. Die Rohdaten bleiben im Log,
//    aber für den Rückblick zählt die bewusste Vollendung.
//  - `mostUsedPreset` ist ein Raw-String ("quickClean", "fullClean"), kein
//    Enum — die View übernimmt die Lokalisierung / Darstellung, das hier
//    ist ein reines Daten-Objekt.
//  - Bei leerem Jahr ist `hasData == false` und die View zeigt einen
//    freundlichen Hinweis statt Null-Zahlen.
//

import Foundation


struct YearInReviewStatistics: Equatable, Sendable {

    /// Jahr, auf das sich die Statistik bezieht (z.B. 2025).
    let year: Int

    /// Anzahl erfolgreich abgeschlossener Reinigungen.
    let totalSessions: Int

    /// Summe der effektiv gelaufenen Sekunden aller abgeschlossenen Sessions.
    let totalDuration: TimeInterval

    /// Preset-Raw-String mit den meisten abgeschlossenen Sessions, oder nil
    /// wenn kein Preset klar vorne liegt (Tie) bzw. keine Sessions da sind.
    let mostUsedPreset: String?

    /// Längste einzelne abgeschlossene Session in Sekunden, 0 wenn leer.
    let longestSession: TimeInterval


    /// Ob das Jahr überhaupt mit abgeschlossenen Sessions gefüllt ist.
    /// Die View zeigt andernfalls einen leeren Zustand.
    var hasData: Bool { totalSessions > 0 }


    // MARK: - Factory

    /// Filtert das übergebene Sessions-Array nach `completed == true` und
    /// nach Kalenderjahr, aggregiert die Statistiken und gibt sie zurück.
    /// `calendar` ist parametrisiert, damit Tests mit einer festen
    /// Zeitzone + Kalender arbeiten können.
    static func compute(
        from sessions: [CleaningSession],
        year: Int,
        calendar: Calendar = .current
    ) -> YearInReviewStatistics {

        let filtered = sessions.filter {
            $0.completed && calendar.component(.year, from: $0.startedAt) == year
        }

        guard !filtered.isEmpty else {
            return YearInReviewStatistics(
                year: year,
                totalSessions: 0,
                totalDuration: 0,
                mostUsedPreset: nil,
                longestSession: 0
            )
        }

        let totalDuration = filtered.reduce(0.0) { $0 + $1.duration }
        let longest = filtered.map(\.duration).max() ?? 0

        // Häufigstes Preset — Counts aufbauen, dann Max. Bei Tie gewinnt
        // der erste alphabetisch, das ist deterministisch und für einen
        // Rückblick gut genug. Produktions-relevanter Tie ist unwahrscheinlich
        // (50-50 über ein ganzes Jahr ist selten).
        var counts: [String: Int] = [:]
        for session in filtered {
            counts[session.preset, default: 0] += 1
        }
        let mostUsed = counts
            .sorted { ($0.value, $1.key) > ($1.value, $0.key) }
            .first?.key

        return YearInReviewStatistics(
            year: year,
            totalSessions: filtered.count,
            totalDuration: totalDuration,
            mostUsedPreset: mostUsed,
            longestSession: longest
        )
    }
}
