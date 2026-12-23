//
//  YearInReviewViewModelTests.swift
//  WipelyTests
//
//  Trigger-Logik-Tests für den Jahresrückblick-ViewModel. Nutzt einen
//  Mock-SessionStore, damit wir die Sessions-Liste kontrollieren, und
//  eine injizierte Now-Closure für deterministische „aktuelles Jahr"-
//  Werte.
//

import Testing
import Foundation
@testable import Wipely


@Suite("YearInReviewViewModel — Trigger-Gate")
@MainActor
struct YearInReviewViewModelTests {

    private var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }

    private func date(year: Int, month: Int = 6, day: Int = 15) -> Date {
        var c = DateComponents()
        c.year = year; c.month = month; c.day = day; c.hour = 12
        return utcCalendar.date(from: c)!
    }

    /// Baut frische AppSettings mit sauberem UserDefaults-Key für
    /// `lastYearInReviewShownFor`.
    private func makeSettings(lastShownFor: Int = 0) -> AppSettings {
        let key = "de.jeskekox.Wipely.settings.lastYearInReviewShownFor"
        UserDefaults.standard.removeObject(forKey: key)
        let settings = AppSettings()
        settings.lastYearInReviewShownFor = lastShownFor
        return settings
    }

    @Test("Öffnet, wenn Vorjahr Daten hat und noch nicht gezeigt wurde")
    func opensWhenEligible() {
        let store = MockStore(sessions: [
            CleaningSession(startedAt: date(year: 2024), duration: 60, preset: "quickClean", completed: true)
        ])
        let settings = makeSettings(lastShownFor: 0)
        let vm = YearInReviewViewModel(calendar: utcCalendar, now: { self.date(year: 2025) })

        let opened = vm.showIfDue(sessionStore: store, settings: settings)
        #expect(opened == true)
        #expect(vm.isPresented == true)
        #expect(vm.statistics?.year == 2024)
        #expect(vm.statistics?.totalSessions == 1)
    }

    @Test("Öffnet nicht, wenn bereits für aktuelles Jahr gezeigt")
    func skipsWhenAlreadyShown() {
        let store = MockStore(sessions: [
            CleaningSession(startedAt: date(year: 2024), duration: 60, preset: "quickClean", completed: true)
        ])
        let settings = makeSettings(lastShownFor: 2025)
        let vm = YearInReviewViewModel(calendar: utcCalendar, now: { self.date(year: 2025) })

        let opened = vm.showIfDue(sessionStore: store, settings: settings)
        #expect(opened == false)
        #expect(vm.isPresented == false)
    }

    @Test("Öffnet nicht, wenn Vorjahr keine Sessions hat")
    func skipsWhenNoData() {
        let store = MockStore(sessions: [])
        let settings = makeSettings(lastShownFor: 0)
        let vm = YearInReviewViewModel(calendar: utcCalendar, now: { self.date(year: 2025) })

        let opened = vm.showIfDue(sessionStore: store, settings: settings)
        #expect(opened == false)
        #expect(vm.isPresented == false)

        // Flag wird trotzdem gesetzt, damit wir nicht jeden Start neu fetchen.
        #expect(settings.lastYearInReviewShownFor == 2025)
    }

    @Test("dismiss() setzt Flag auf aktuelles Jahr")
    func dismissSetsFlag() {
        let settings = makeSettings(lastShownFor: 0)
        let vm = YearInReviewViewModel(calendar: utcCalendar, now: { self.date(year: 2025) })

        // Ohne showIfDue() direkt rufen — simuliert forceShow-Fall
        vm.isPresented = true
        vm.dismiss(settings: settings)

        #expect(vm.isPresented == false)
        #expect(settings.lastYearInReviewShownFor == 2025)
    }
}


// MARK: - Mock

@MainActor
private final class MockStore: SessionStoring {
    var sessions: [CleaningSession]

    init(sessions: [CleaningSession]) {
        self.sessions = sessions
    }

    func save(_ session: CleaningSession) throws {
        sessions.append(session)
    }

    func fetchAll() throws -> [CleaningSession] {
        sessions
    }
}
