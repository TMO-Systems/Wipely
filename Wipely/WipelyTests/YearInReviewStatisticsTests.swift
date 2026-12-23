//
//  YearInReviewStatisticsTests.swift
//  WipelyTests
//
//  Unit-Tests für die Aggregations-Logik des Jahresrückblicks. Wir testen
//  nur die pure Funktion `compute(from:year:)` — keine SwiftData-Instanzen
//  nötig, weil CleaningSession als reines Init-Objekt funktioniert.
//

import Testing
import Foundation
@testable import Wipely


@Suite("YearInReviewStatistics — Aggregation")
@MainActor
struct YearInReviewStatisticsTests {

    /// UTC-Kalender, damit Zeitzone-Grenzen die Tests nicht kippen.
    private var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }

    /// Baut ein Date im UTC-Kalender für die Tests.
    private func date(year: Int, month: Int = 6, day: Int = 15) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        return utcCalendar.date(from: components)!
    }

    @Test("Leeres Sessions-Array → hasData == false")
    func emptyInput() {
        let stats = YearInReviewStatistics.compute(
            from: [],
            year: 2025,
            calendar: utcCalendar
        )

        #expect(stats.year == 2025)
        #expect(stats.totalSessions == 0)
        #expect(stats.totalDuration == 0)
        #expect(stats.mostUsedPreset == nil)
        #expect(stats.longestSession == 0)
        #expect(stats.hasData == false)
    }

    @Test("Nur completed Sessions fließen ein")
    func filtersIncompleteSessions() {
        let sessions = [
            CleaningSession(startedAt: date(year: 2025), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(year: 2025), duration: 60, preset: "quickClean", completed: false),  // filtered
            CleaningSession(startedAt: date(year: 2025), duration: 60, preset: "quickClean", completed: true),
        ]

        let stats = YearInReviewStatistics.compute(from: sessions, year: 2025, calendar: utcCalendar)
        #expect(stats.totalSessions == 2)
    }

    @Test("Sessions aus anderem Jahr werden ausgefiltert")
    func filtersWrongYear() {
        let sessions = [
            CleaningSession(startedAt: date(year: 2024), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(year: 2025), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(year: 2026), duration: 60, preset: "quickClean", completed: true),
        ]

        let stats = YearInReviewStatistics.compute(from: sessions, year: 2025, calendar: utcCalendar)
        #expect(stats.totalSessions == 1)
    }

    @Test("Total-Duration summiert alle gefilterten Sessions")
    func totalDurationSums() {
        let sessions = [
            CleaningSession(startedAt: date(year: 2025), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(year: 2025), duration: 90, preset: "fullClean", completed: true),
            CleaningSession(startedAt: date(year: 2025), duration: 45, preset: "quickClean", completed: true),
        ]

        let stats = YearInReviewStatistics.compute(from: sessions, year: 2025, calendar: utcCalendar)
        #expect(stats.totalDuration == 195)
    }

    @Test("MostUsedPreset bei klarer Mehrheit")
    func mostUsedPresetMajority() {
        let sessions = [
            CleaningSession(startedAt: date(year: 2025), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(year: 2025), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(year: 2025), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(year: 2025), duration: 60, preset: "fullClean",  completed: true),
        ]

        let stats = YearInReviewStatistics.compute(from: sessions, year: 2025, calendar: utcCalendar)
        #expect(stats.mostUsedPreset == "quickClean")
    }

    @Test("LongestSession nimmt das Maximum")
    func longestSessionIsMax() {
        let sessions = [
            CleaningSession(startedAt: date(year: 2025), duration: 60,  preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(year: 2025), duration: 180, preset: "fullClean",  completed: true),
            CleaningSession(startedAt: date(year: 2025), duration: 120, preset: "fullClean",  completed: true),
        ]

        let stats = YearInReviewStatistics.compute(from: sessions, year: 2025, calendar: utcCalendar)
        #expect(stats.longestSession == 180)
    }

    @Test("Kombinierte Aggregation mit Misch-Daten")
    func combinedAggregation() {
        let sessions = [
            CleaningSession(startedAt: date(year: 2024), duration: 9999, preset: "quickClean", completed: true), // wrong year
            CleaningSession(startedAt: date(year: 2025), duration: 60,   preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(year: 2025), duration: 120,  preset: "fullClean",  completed: true),
            CleaningSession(startedAt: date(year: 2025), duration: 60,   preset: "quickClean", completed: false), // aborted
            CleaningSession(startedAt: date(year: 2025), duration: 30,   preset: "quickClean", completed: true),
        ]

        let stats = YearInReviewStatistics.compute(from: sessions, year: 2025, calendar: utcCalendar)
        #expect(stats.totalSessions == 3)
        #expect(stats.totalDuration == 210)
        #expect(stats.mostUsedPreset == "quickClean")
        #expect(stats.longestSession == 120)
        #expect(stats.hasData == true)
    }
}
