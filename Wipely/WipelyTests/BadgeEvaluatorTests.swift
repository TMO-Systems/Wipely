//
//  BadgeEvaluatorTests.swift
//  WipelyTests
//
//  Tests für die deterministische Badge-Auswertung gegen
//  CleaningSession-Daten. Stellt sicher, dass Schwellwerte exakt
//  greifen (6 Sessions ≠ Frischling, 7 = Frischling).
//

import Testing
import Foundation
@testable import Wipely


@Suite("BadgeEvaluator — Unlock-Logik")
@MainActor
struct BadgeEvaluatorTests {

    private var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }

    private func session(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12, duration: TimeInterval = 60, preset: String = "quickClean", completed: Bool = true) -> CleaningSession {
        var c = DateComponents()
        c.year = y; c.month = m; c.day = d; c.hour = hour
        let start = utcCalendar.date(from: c)!
        return CleaningSession(startedAt: start, duration: duration, preset: preset, completed: completed)
    }


    @Test("Leeres Input → kein Badge freigeschaltet")
    func emptyInput() {
        let unlocked = BadgeEvaluator.evaluate(sessions: [], longestStreak: 0, calendar: utcCalendar)
        #expect(unlocked.isEmpty)
    }


    @Test("Nur abgebrochene Sessions → kein Badge")
    func onlyAborted() {
        let sessions = [
            session(2026, 4, 1, completed: false),
            session(2026, 4, 2, completed: false),
        ]
        let unlocked = BadgeEvaluator.evaluate(sessions: sessions, longestStreak: 0, calendar: utcCalendar)
        #expect(unlocked.isEmpty)
    }


    @Test("Erste Reinigung freigeschaltet ab 1 Session")
    func firstClean() {
        let sessions = [session(2026, 4, 1)]
        let unlocked = BadgeEvaluator.evaluate(sessions: sessions, longestStreak: 1, calendar: utcCalendar)
        #expect(unlocked.contains(.firstClean))
        #expect(!unlocked.contains(.sevenSessions))
    }


    @Test("Frischling exakt bei 7 — nicht bei 6")
    func sevenSessionsThreshold() {
        let six = (1...6).map { session(2026, 4, $0) }
        let unlockedSix = BadgeEvaluator.evaluate(sessions: six, longestStreak: 6, calendar: utcCalendar)
        #expect(!unlockedSix.contains(.sevenSessions))

        let seven = (1...7).map { session(2026, 4, $0) }
        let unlockedSeven = BadgeEvaluator.evaluate(sessions: seven, longestStreak: 7, calendar: utcCalendar)
        #expect(unlockedSeven.contains(.sevenSessions))
    }


    @Test("Routinier ab 30, Putzprofi ab 100")
    func sessionMilestones() {
        let thirty = (1...30).map { session(2026, 4, ($0 - 1) % 30 + 1) }
        let unlocked30 = BadgeEvaluator.evaluate(sessions: thirty, longestStreak: 30, calendar: utcCalendar)
        #expect(unlocked30.contains(.thirtySessions))
        #expect(!unlocked30.contains(.hundredSessions))

        // 100 Sessions verteilt auf 100 Tage
        var sessions100: [CleaningSession] = []
        for i in 0..<100 {
            let day = utcCalendar.date(byAdding: .day, value: i, to: utcCalendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 12))!)!
            sessions100.append(CleaningSession(startedAt: day, duration: 60, preset: "quickClean", completed: true))
        }
        let unlocked100 = BadgeEvaluator.evaluate(sessions: sessions100, longestStreak: 100, calendar: utcCalendar)
        #expect(unlocked100.contains(.hundredSessions))
    }


    @Test("Wochenstreak ab Streak 7, Monatsstreak ab Streak 30")
    func streakBadges() {
        let dummy = [session(2026, 4, 1)]
        let week = BadgeEvaluator.evaluate(sessions: dummy, longestStreak: 7, calendar: utcCalendar)
        #expect(week.contains(.weekStreak))
        #expect(!week.contains(.monthStreak))

        let month = BadgeEvaluator.evaluate(sessions: dummy, longestStreak: 30, calendar: utcCalendar)
        #expect(month.contains(.weekStreak))
        #expect(month.contains(.monthStreak))
    }


    @Test("Frühaufsteher: Session vor 7 Uhr")
    func earlyBird() {
        let sessions = [session(2026, 4, 1, hour: 6)]
        let unlocked = BadgeEvaluator.evaluate(sessions: sessions, longestStreak: 1, calendar: utcCalendar)
        #expect(unlocked.contains(.earlyBird))
        #expect(!unlocked.contains(.nightOwl))

        let lateOnly = [session(2026, 4, 1, hour: 14)]
        let unlockedLate = BadgeEvaluator.evaluate(sessions: lateOnly, longestStreak: 1, calendar: utcCalendar)
        #expect(!unlockedLate.contains(.earlyBird))
    }


    @Test("Nachteule: Session ab 22 Uhr")
    func nightOwl() {
        let sessions = [session(2026, 4, 1, hour: 22)]
        let unlocked = BadgeEvaluator.evaluate(sessions: sessions, longestStreak: 1, calendar: utcCalendar)
        #expect(unlocked.contains(.nightOwl))
    }


    @Test("Marathon: Session ≥ 300 Sekunden")
    func marathon() {
        let exact = [session(2026, 4, 1, duration: 300)]
        let unlockedExact = BadgeEvaluator.evaluate(sessions: exact, longestStreak: 1, calendar: utcCalendar)
        #expect(unlockedExact.contains(.marathon))

        let belowThreshold = [session(2026, 4, 1, duration: 299)]
        let unlockedBelow = BadgeEvaluator.evaluate(sessions: belowThreshold, longestStreak: 1, calendar: utcCalendar)
        #expect(!unlockedBelow.contains(.marathon))
    }


    @Test("Hattrick: 3 Sessions am selben Kalendertag")
    func hatTrick() {
        let sessions = [
            session(2026, 4, 1, hour: 8),
            session(2026, 4, 1, hour: 12),
            session(2026, 4, 1, hour: 18),
        ]
        let unlocked = BadgeEvaluator.evaluate(sessions: sessions, longestStreak: 1, calendar: utcCalendar)
        #expect(unlocked.contains(.hatTrick))

        // 3 Sessions auf 3 verschiedene Tage → kein Hattrick
        let spread = [
            session(2026, 4, 1),
            session(2026, 4, 2),
            session(2026, 4, 3),
        ]
        let unlockedSpread = BadgeEvaluator.evaluate(sessions: spread, longestStreak: 3, calendar: utcCalendar)
        #expect(!unlockedSpread.contains(.hatTrick))
    }


    @Test("Treue Seele: 30 verschiedene Tage")
    func loyalSoul() {
        // 30 verschiedene Tage je 1 Session
        var sessions: [CleaningSession] = []
        for day in 1...30 {
            sessions.append(session(2026, 1, day))
        }
        let unlocked = BadgeEvaluator.evaluate(sessions: sessions, longestStreak: 30, calendar: utcCalendar)
        #expect(unlocked.contains(.loyalSoul))

        // 30 Sessions am selben Tag → KEIN loyalSoul (1 Tag)
        let sameDay = (0..<30).map { _ in session(2026, 4, 1) }
        let unlockedSame = BadgeEvaluator.evaluate(sessions: sameDay, longestStreak: 1, calendar: utcCalendar)
        #expect(!unlockedSame.contains(.loyalSoul))
    }


    @Test("Jahresbegleiter: 100 verschiedene Tage")
    func yearCompanion() {
        var sessions: [CleaningSession] = []
        let start = utcCalendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 12))!
        for i in 0..<100 {
            let d = utcCalendar.date(byAdding: .day, value: i, to: start)!
            sessions.append(CleaningSession(startedAt: d, duration: 60, preset: "quickClean", completed: true))
        }
        let unlocked = BadgeEvaluator.evaluate(sessions: sessions, longestStreak: 100, calendar: utcCalendar)
        #expect(unlocked.contains(.yearCompanion))
        #expect(unlocked.contains(.loyalSoul)) // muss auch noch da sein
    }


    @Test("Alle 12 Badges erreichbar — kombinierter Profi-User")
    func everyBadgePossible() {
        // Konstruiere einen User, der alles erreicht: 100+ Sessions, 100+
        // Tage Streak, Marathon, Hattrick, Frühaufsteher, Nachteule.
        var sessions: [CleaningSession] = []
        let start = utcCalendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 12))!
        for i in 0..<100 {
            let d = utcCalendar.date(byAdding: .day, value: i, to: start)!
            sessions.append(CleaningSession(startedAt: d, duration: 60, preset: "quickClean", completed: true))
        }
        // Dazu spezielle Marker-Sessions
        sessions.append(session(2026, 4, 28, hour: 6, duration: 60))   // earlyBird
        sessions.append(session(2026, 4, 28, hour: 23, duration: 60))  // nightOwl
        sessions.append(session(2026, 4, 28, hour: 12, duration: 600)) // marathon + 3rd of day → hatTrick (with the 100-loop one)

        // Force: an einem Tag 3 Sessions
        sessions.append(session(2026, 5, 1, hour: 9))
        sessions.append(session(2026, 5, 1, hour: 13))
        sessions.append(session(2026, 5, 1, hour: 19))

        let unlocked = BadgeEvaluator.evaluate(sessions: sessions, longestStreak: 100, calendar: utcCalendar)
        #expect(unlocked.count == Badge.allCases.count)
    }
}
