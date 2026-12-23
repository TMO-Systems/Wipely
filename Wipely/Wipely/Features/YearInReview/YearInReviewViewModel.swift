//
//  YearInReviewViewModel.swift
//  Wipely › Features › YearInReview
//
//  ViewModel für den Jahresrückblick-Dialog. Entscheidet, ob der Rückblick
//  angezeigt werden soll, lädt bei Bedarf die Statistik aus dem
//  SessionStore und kümmert sich um die „schon-gesehen"-Persistenz.
//
//  TRIGGER-LOGIK
//  Der Rückblick wird gezeigt, wenn **alle** folgenden Bedingungen erfüllt
//  sind:
//    1. Das aktuelle Kalenderjahr ist > AppSettings.lastYearInReviewShownFor
//    2. Im Vorjahr gab es mindestens eine abgeschlossene Session
//  Sobald der User den Dialog wegklickt (oder manuell schließt), wird
//  `lastYearInReviewShownFor = aktuelles Jahr` gesetzt — pro Jahreswechsel
//  taucht er also höchstens einmal auf.
//
//  Debug-Hook: `forceShow()` umgeht die Jahr-Prüfung und ist nur im
//  Debug-Build verfügbar. Praktisch, um die Darstellung auch mitten im
//  Jahr zu testen, ohne das System-Datum zu manipulieren.
//

import Foundation
import os


@MainActor
@Observable
final class YearInReviewViewModel {

    // MARK: Observable State

    /// Ob der Rückblick-Dialog gerade angezeigt werden soll.
    var isPresented: Bool = false

    /// Die geladene Statistik für das zu zeigende Jahr. Nil, solange
    /// `isPresented == false`.
    private(set) var statistics: YearInReviewStatistics?


    // MARK: Dependencies

    private let calendar: Calendar
    private let now: () -> Date

    init(calendar: Calendar = .current, now: @escaping () -> Date = { Date() }) {
        self.calendar = calendar
        self.now = now
    }


    // MARK: Public API

    /// Prüft Trigger-Bedingungen und öffnet ggf. den Dialog. Wird vom
    /// MainWindowView.onAppear aufgerufen.
    /// - Returns: true, wenn der Rückblick geöffnet wurde. Hilfreich für Tests.
    @discardableResult
    func showIfDue(sessionStore: SessionStoring, settings: AppSettings) -> Bool {
        let currentYear = calendar.component(.year, from: now())
        let previousYear = currentYear - 1

        // Bedingung 1: noch nicht für dieses Kalenderjahr gezeigt
        guard currentYear > settings.lastYearInReviewShownFor else {
            return false
        }

        // Bedingung 2: im Vorjahr gab es überhaupt was zu zeigen
        let sessions: [CleaningSession]
        do {
            sessions = try sessionStore.fetchAll()
        } catch {
            WipelyLogger.persistence.error(
                "YearInReview: Session-Fetch fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
            return false
        }

        let stats = YearInReviewStatistics.compute(
            from: sessions,
            year: previousYear,
            calendar: calendar
        )

        guard stats.hasData else {
            // Keine Sessions im Vorjahr → silent skip. Flag trotzdem setzen,
            // damit wir nicht bei jedem Start neu fetchen (kleine Optimierung
            // für den Fall, dass der User erst mitten im Jahr anfängt).
            settings.lastYearInReviewShownFor = currentYear
            return false
        }

        WipelyLogger.ui.info(
            "YearInReview für \(previousYear, privacy: .public) wird geöffnet (\(stats.totalSessions, privacy: .public) Sessions)"
        )

        self.statistics = stats
        self.isPresented = true
        return true
    }

    /// Schließt den Dialog und markiert das aktuelle Jahr als „gesehen".
    func dismiss(settings: AppSettings) {
        let currentYear = calendar.component(.year, from: now())
        settings.lastYearInReviewShownFor = currentYear
        isPresented = false
        statistics = nil
    }


    #if DEBUG
    /// Debug-Einstieg: öffnet den Rückblick mit den Vorjahres-Daten ohne
    /// Jahr-Gate, damit die Darstellung live testbar ist.
    func forceShow(sessionStore: SessionStoring) {
        let currentYear = calendar.component(.year, from: now())
        let previousYear = currentYear - 1

        let sessions = (try? sessionStore.fetchAll()) ?? []
        let stats = YearInReviewStatistics.compute(
            from: sessions,
            year: previousYear,
            calendar: calendar
        )

        self.statistics = stats
        self.isPresented = true
    }
    #endif
}
