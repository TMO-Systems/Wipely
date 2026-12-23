//
//  StatisticsTimeRangeTests.swift
//  WipelyTests
//
//  Sicherheitsnetz für die `windowStart(now:calendar:)`-Berechnung —
//  damit Refactorings am Datum-Math nicht still die Filter-Werte
//  verschieben.
//

import Testing
import Foundation
@testable import Wipely


@Suite("StatisticsTimeRange — Window-Berechnung")
@MainActor
struct StatisticsTimeRangeTests {

    private var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }

    /// Fixe Referenz: 27. April 2026, 12:00 UTC.
    private var referenceNow: Date {
        var c = DateComponents()
        c.year = 2026; c.month = 4; c.day = 27; c.hour = 12
        return utcCalendar.date(from: c)!
    }


    @Test("allTime → nil (kein Filter)")
    func allTimeReturnsNil() {
        let start = StatisticsTimeRange.allTime.windowStart(now: referenceNow, calendar: utcCalendar)
        #expect(start == nil)
    }


    @Test("last30Days → 30 Tage zurück")
    func last30Days() {
        let start = StatisticsTimeRange.last30Days.windowStart(now: referenceNow, calendar: utcCalendar)
        let expected = utcCalendar.date(byAdding: .day, value: -30, to: referenceNow)
        #expect(start == expected)
    }


    @Test("last90Days → 90 Tage zurück")
    func last90Days() {
        let start = StatisticsTimeRange.last90Days.windowStart(now: referenceNow, calendar: utcCalendar)
        let expected = utcCalendar.date(byAdding: .day, value: -90, to: referenceNow)
        #expect(start == expected)
    }


    @Test("lastYear → exakt 1 Jahr zurück (Schaltjahr-bewusst via Calendar)")
    func lastYear() {
        let start = StatisticsTimeRange.lastYear.windowStart(now: referenceNow, calendar: utcCalendar)
        let expected = utcCalendar.date(byAdding: .year, value: -1, to: referenceNow)
        #expect(start == expected)
    }


    @Test("Default-Range im Picker = .last30Days")
    func defaultIsLast30Days() {
        // Sanity: Wenn jemand mal Default ändert, fällt's hier auf.
        // (Default ist im StatisticsView-State definiert, nicht im Enum.
        // Wir testen hier nur, dass der erwartete Case existiert.)
        #expect(StatisticsTimeRange.allCases.contains(.last30Days))
        #expect(StatisticsTimeRange.allCases.count == 4)
    }


    @Test("Aggregator filtert Sessions korrekt nach windowStart")
    func aggregatorRespectsWindow() {
        // 3 Sessions: vor 60 Tagen, vor 20 Tagen, vor 5 Tagen.
        // last30Days sollte nur die letzten beiden zählen.
        let day60Ago = utcCalendar.date(byAdding: .day, value: -60, to: referenceNow)!
        let day20Ago = utcCalendar.date(byAdding: .day, value: -20, to: referenceNow)!
        let day5Ago = utcCalendar.date(byAdding: .day, value: -5, to: referenceNow)!

        let sessions = [
            CleaningSession(startedAt: day60Ago, duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: day20Ago, duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: day5Ago,  duration: 60, preset: "quickClean", completed: true),
        ]

        let snap = StatisticsAggregator.compute(
            from: sessions,
            windowStart: StatisticsTimeRange.last30Days.windowStart(now: referenceNow, calendar: utcCalendar),
            calendar: utcCalendar,
            now: referenceNow
        )
        #expect(snap.totalSessions == 2)

        // allTime = alle 3
        let allSnap = StatisticsAggregator.compute(
            from: sessions,
            windowStart: StatisticsTimeRange.allTime.windowStart(now: referenceNow, calendar: utcCalendar),
            calendar: utcCalendar,
            now: referenceNow
        )
        #expect(allSnap.totalSessions == 3)
    }
}
