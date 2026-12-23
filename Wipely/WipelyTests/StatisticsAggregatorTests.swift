//
//  StatisticsAggregatorTests.swift
//  WipelyTests
//
//  Tests für die Pure-Funktion `StatisticsAggregator.compute(...)`.
//  Wir nutzen einen UTC-Kalender für deterministische Zeitzonen-Grenzen
//  und konstruieren CleaningSession direkt (ohne SwiftData-Container).
//

import Testing
import Foundation
@testable import Wipely


@Suite("StatisticsAggregator — Aggregation")
@MainActor
struct StatisticsAggregatorTests {

    private var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }

    /// Hilfsfunktion: baut ein Date im UTC-Kalender.
    private func date(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12) -> Date {
        var c = DateComponents()
        c.year = y; c.month = m; c.day = d; c.hour = hour
        return utcCalendar.date(from: c)!
    }


    @Test("Leeres Input → empty Snapshot")
    func emptyInput() {
        let snap = StatisticsAggregator.compute(from: [], calendar: utcCalendar)
        #expect(snap == .empty)
        #expect(snap.totalSessions == 0)
        #expect(snap.dayBuckets.isEmpty)
    }


    @Test("Nur abgebrochene Sessions → empty (Filter completed)")
    func onlyAborted() {
        let sessions = [
            CleaningSession(startedAt: date(2026, 4, 1), duration: 60, preset: "quickClean", completed: false),
            CleaningSession(startedAt: date(2026, 4, 2), duration: 60, preset: "quickClean", completed: false),
        ]
        let snap = StatisticsAggregator.compute(from: sessions, calendar: utcCalendar)
        #expect(snap.totalSessions == 0)
    }


    @Test("Single Session → Total/Longest = Session-Werte, Distribution Single")
    func singleSession() {
        let sessions = [
            CleaningSession(startedAt: date(2026, 4, 10), duration: 90, preset: "quickClean", completed: true),
        ]
        let snap = StatisticsAggregator.compute(
            from: sessions,
            calendar: utcCalendar,
            now: date(2026, 4, 15)
        )
        #expect(snap.totalSessions == 1)
        #expect(snap.totalDuration == 90)
        #expect(snap.longestSessionDuration == 90)
        #expect(snap.mostUsedPreset == "quickClean")
        #expect(snap.presetDistribution.count == 1)
        #expect(snap.dayBuckets.count == 1)
    }


    @Test("Mehrere Presets → Distribution sortiert absteigend")
    func multiplePresets() {
        let sessions = [
            CleaningSession(startedAt: date(2026, 4, 1), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 2), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 3), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 4), duration: 60, preset: "fullClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 5), duration: 60, preset: "fullClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 6), duration: 60, preset: "infinite", completed: true),
        ]
        let snap = StatisticsAggregator.compute(from: sessions, calendar: utcCalendar)
        #expect(snap.presetDistribution.first?.presetRawValue == "quickClean")
        #expect(snap.presetDistribution.first?.count == 3)
        #expect(snap.presetDistribution.last?.presetRawValue == "infinite")
        #expect(snap.mostUsedPreset == "quickClean")
    }


    @Test("Tie-Breaker bei gleichem Count: alphabetisch")
    func tieBreakAlphabetic() {
        let sessions = [
            CleaningSession(startedAt: date(2026, 4, 1), duration: 60, preset: "zebra", completed: true),
            CleaningSession(startedAt: date(2026, 4, 2), duration: 60, preset: "alpha", completed: true),
        ]
        let snap = StatisticsAggregator.compute(from: sessions, calendar: utcCalendar)
        #expect(snap.mostUsedPreset == "alpha")
    }


    @Test("Längste Session — über alle Sessions korrekt")
    func longest() {
        let sessions = [
            CleaningSession(startedAt: date(2026, 4, 1), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 2), duration: 600, preset: "fullClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 3), duration: 180, preset: "quickClean", completed: true),
        ]
        let snap = StatisticsAggregator.compute(from: sessions, calendar: utcCalendar)
        #expect(snap.longestSessionDuration == 600)
    }


    @Test("Day-Buckets gruppieren auf Mitternacht (lokale Zeit)")
    func dayBucketsGrouping() {
        // Drei Sessions am selben Tag, eine am nächsten — sollten 2 Buckets ergeben
        let sessions = [
            CleaningSession(startedAt: date(2026, 4, 10, hour: 8),  duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 10, hour: 14), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 10, hour: 22), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 11, hour: 9),  duration: 60, preset: "quickClean", completed: true),
        ]
        let snap = StatisticsAggregator.compute(from: sessions, calendar: utcCalendar)
        #expect(snap.dayBuckets.count == 2)
        #expect(snap.dayBuckets.first?.count == 3)
        #expect(snap.dayBuckets.last?.count == 1)
    }


    @Test("Wochen-Trend: ohne Vorwoche → nil")
    func trendNilWithoutLastWeek() {
        let sessions = [
            CleaningSession(startedAt: date(2026, 4, 27), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 28), duration: 60, preset: "quickClean", completed: true),
        ]
        let snap = StatisticsAggregator.compute(
            from: sessions,
            calendar: utcCalendar,
            now: date(2026, 4, 30)
        )
        #expect(snap.trendDeltaPercent == nil)
    }


    @Test("Wochen-Trend: 4 vs. 2 Sessions → +100 %")
    func trendPositive() {
        // Letzte Woche (KW 17, 2026): 2 Sessions
        // Diese Woche (KW 18, 2026): 4 Sessions
        let sessions = [
            // Last week — Mon 20 Apr + Tue 21 Apr
            CleaningSession(startedAt: date(2026, 4, 20), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 21), duration: 60, preset: "quickClean", completed: true),
            // This week — Mon 27 Apr - Thu 30 Apr
            CleaningSession(startedAt: date(2026, 4, 27), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 28), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 29), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 30), duration: 60, preset: "quickClean", completed: true),
        ]
        let snap = StatisticsAggregator.compute(
            from: sessions,
            calendar: utcCalendar,
            now: date(2026, 4, 30)
        )
        #expect(snap.trendDeltaPercent != nil)
        #expect(abs((snap.trendDeltaPercent ?? 0) - 100.0) < 0.01)
    }


    @Test("Window-Filter: nur Sessions im Fenster werden gezählt")
    func windowFilter() {
        let sessions = [
            CleaningSession(startedAt: date(2026, 1, 1), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 1), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 7, 1), duration: 60, preset: "quickClean", completed: true),
        ]
        let snap = StatisticsAggregator.compute(
            from: sessions,
            windowStart: date(2026, 3, 1),
            windowEnd: date(2026, 6, 1),
            calendar: utcCalendar
        )
        #expect(snap.totalSessions == 1)
    }


    @Test("Average per Week: bei einzelner Session in der Woche → 1.0")
    func averagePerWeek() {
        let sessions = [
            CleaningSession(startedAt: date(2026, 4, 28), duration: 60, preset: "quickClean", completed: true),
        ]
        let snap = StatisticsAggregator.compute(
            from: sessions,
            calendar: utcCalendar,
            now: date(2026, 4, 28)
        )
        // weeksBetween clamps to min 1 → 1/1 = 1.0
        #expect(snap.averageSessionsPerWeek == 1.0)
    }
}
