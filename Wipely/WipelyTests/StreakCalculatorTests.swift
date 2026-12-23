//
//  StreakCalculatorTests.swift
//  WipelyTests
//
//  Tests für die Streak-Berechnung inklusive Freeze-Mechanik.
//

import Testing
import Foundation
@testable import Wipely


@Suite("StreakCalculator — Aktuelle/Längste Streak + Freeze")
@MainActor
struct StreakCalculatorTests {

    private var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }

    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        var c = DateComponents()
        c.year = y; c.month = m; c.day = d; c.hour = 12
        return utcCalendar.date(from: c)!
    }


    @Test("Leeres Sessions-Array → current = 0, longest = 0")
    func emptyInput() {
        let result = StreakCalculator.compute(
            from: [],
            today: date(2026, 4, 27),
            calendar: utcCalendar
        )
        #expect(result.current == 0)
        #expect(result.longest == 0)
    }


    @Test("Heute eine Session → current = 1")
    func todaySession() {
        let sessions = [
            CleaningSession(startedAt: date(2026, 4, 27), duration: 60, preset: "quickClean", completed: true),
        ]
        let result = StreakCalculator.compute(
            from: sessions,
            today: date(2026, 4, 27),
            calendar: utcCalendar
        )
        #expect(result.current == 1)
        #expect(result.longest == 1)
    }


    @Test("3 Tage in Folge → current = 3")
    func threeInRow() {
        let sessions = [
            CleaningSession(startedAt: date(2026, 4, 25), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 26), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 27), duration: 60, preset: "quickClean", completed: true),
        ]
        let result = StreakCalculator.compute(
            from: sessions,
            today: date(2026, 4, 27),
            calendar: utcCalendar
        )
        #expect(result.current == 3)
        #expect(result.longest == 3)
    }


    @Test("Lücke ohne Freeze → Streak bricht")
    func gapBreaksStreak() {
        // Sessions am 24. und 27. — Lücke am 25. + 26.
        let sessions = [
            CleaningSession(startedAt: date(2026, 4, 24), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 27), duration: 60, preset: "quickClean", completed: true),
        ]
        let result = StreakCalculator.compute(
            from: sessions,
            today: date(2026, 4, 27),
            freezesAvailable: 0,
            calendar: utcCalendar
        )
        // Heute (27.) zählt, aber gestern (26.) hat keine Session und kein Freeze
        // → bricht nach 1 Tag ab.
        #expect(result.current == 1)
    }


    @Test("Lücke mit Freeze → Streak gerettet, Freeze konsumiert")
    func gapWithFreezeRescued() {
        // 24. Session, 25. Lücke, 26. Lücke, 27. Session — heute
        // Mit 1 Freeze rettet die Mechanik einen Tag.
        let sessions = [
            CleaningSession(startedAt: date(2026, 4, 25), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 27), duration: 60, preset: "quickClean", completed: true),
        ]
        let result = StreakCalculator.compute(
            from: sessions,
            today: date(2026, 4, 27),
            freezesAvailable: 1,
            calendar: utcCalendar
        )
        // 27 (real) + 26 (gefroren) + 25 (real) = 3
        #expect(result.current == 3)
        #expect(result.newlyConsumedFreezes.count == 1)
    }


    @Test("Heute keine Session, gestern Session, 1 Freeze → 2 Tage gerettet")
    func todayMissedFreezeRescues() {
        // Gestern (26.) hat eine Session, heute (27.) nicht.
        let sessions = [
            CleaningSession(startedAt: date(2026, 4, 26), duration: 60, preset: "quickClean", completed: true),
        ]
        let result = StreakCalculator.compute(
            from: sessions,
            today: date(2026, 4, 27),
            freezesAvailable: 1,
            calendar: utcCalendar
        )
        // Heute (gefroren) + gestern (real) = 2
        #expect(result.current == 2)
        #expect(result.newlyConsumedFreezes.count == 1)
    }


    @Test("Previously frozen day zählt wie ein normaler Reinigungstag")
    func previouslyFrozen() {
        let sessions = [
            CleaningSession(startedAt: date(2026, 4, 25), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 27), duration: 60, preset: "quickClean", completed: true),
        ]
        let result = StreakCalculator.compute(
            from: sessions,
            today: date(2026, 4, 27),
            previouslyFrozen: [date(2026, 4, 26)],
            freezesAvailable: 0,
            calendar: utcCalendar
        )
        // 27 + 26 (already frozen) + 25 = 3, kein neuer Freeze konsumiert
        #expect(result.current == 3)
        #expect(result.newlyConsumedFreezes.isEmpty)
    }


    @Test("Längste Streak — auch wenn aktuelle bereits gebrochen")
    func longestPreservedAfterBreak() {
        // 5-Tage-Block in der Vergangenheit, dann lange Lücke, heute eine Session
        let sessions = [
            CleaningSession(startedAt: date(2026, 1, 1), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 1, 2), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 1, 3), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 1, 4), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 1, 5), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 27), duration: 60, preset: "quickClean", completed: true),
        ]
        let result = StreakCalculator.compute(
            from: sessions,
            today: date(2026, 4, 27),
            freezesAvailable: 0,
            calendar: utcCalendar
        )
        #expect(result.current == 1)
        #expect(result.longest == 5)
    }


    @Test("freezesEarned: 0 Streak → 0, 7 → 1, 14 → 2, 21 → 2 (cap)")
    func freezesEarnedFormula() {
        #expect(StreakCalculator.freezesEarned(for: 0) == 0)
        #expect(StreakCalculator.freezesEarned(for: 6) == 0)
        #expect(StreakCalculator.freezesEarned(for: 7) == 1)
        #expect(StreakCalculator.freezesEarned(for: 13) == 1)
        #expect(StreakCalculator.freezesEarned(for: 14) == 2)
        #expect(StreakCalculator.freezesEarned(for: 21) == 2)
        #expect(StreakCalculator.freezesEarned(for: 100) == 2)
    }


    @Test("freezesEarned mit individuellem Cap")
    func freezesEarnedWithCustomCap() {
        #expect(StreakCalculator.freezesEarned(for: 35, cap: 5) == 5)
        #expect(StreakCalculator.freezesEarned(for: 14, cap: 5) == 2)
    }


    @Test("Mehrere Sessions am selben Tag zählen als ein Tag")
    func multipleSessionsSameDay() {
        let sessions = [
            CleaningSession(startedAt: date(2026, 4, 27), duration: 60, preset: "quickClean", completed: true),
            CleaningSession(startedAt: date(2026, 4, 27), duration: 60, preset: "fullClean",  completed: true),
            CleaningSession(startedAt: date(2026, 4, 27), duration: 60, preset: "quickClean", completed: true),
        ]
        let result = StreakCalculator.compute(
            from: sessions,
            today: date(2026, 4, 27),
            calendar: utcCalendar
        )
        #expect(result.current == 1)
    }


    @Test("Abgebrochene Sessions werden ignoriert")
    func abortedSessionsIgnored() {
        let sessions = [
            CleaningSession(startedAt: date(2026, 4, 27), duration: 60, preset: "quickClean", completed: false),
        ]
        let result = StreakCalculator.compute(
            from: sessions,
            today: date(2026, 4, 27),
            calendar: utcCalendar
        )
        #expect(result.current == 0)
    }
}
