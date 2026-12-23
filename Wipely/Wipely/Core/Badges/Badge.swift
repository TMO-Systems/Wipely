//
//  Badge.swift
//  Wipely › Core › Badges
//
//  Definiert alle Badges + die Bewertung gegen einen Session-Datensatz.
//
//  PRINZIP
//  Jedes Badge wird ausschließlich aus den `CleaningSession`-Daten
//  abgeleitet — keine zusätzliche Telemetrie nötig. Damit ist die
//  Badge-Vergabe deterministisch und reproduzierbar: dieselben Sessions
//  → dieselben Badges, jederzeit. Der Badge-Status wird zusätzlich in
//  `AppSettings.unlockedBadges` mit Erst-Erreichungs-Datum persistiert,
//  damit „freigeschaltet am 12. April 2026" stabil bleibt, auch wenn
//  der User später Sessions löscht.
//
//  ERWEITERUNG
//  Neue Badges → Case ergänzen + `criterion` + Anzeige-Properties.
//  Keine Migration nötig, weil unbekannte Cases beim Decode des
//  Persistenz-Caches einfach ignoriert werden.
//

import Foundation


enum Badge: String, CaseIterable, Identifiable, Sendable, Codable {

    case firstClean        // Erste Reinigung überhaupt
    case sevenSessions     // 7 abgeschlossene Sessions
    case thirtySessions    // 30 Sessions
    case hundredSessions   // 100 Sessions
    case weekStreak        // 7 Tage am Stück
    case monthStreak       // 30 Tage am Stück
    case earlyBird         // Session vor 7:00 Uhr gestartet
    case nightOwl          // Session nach 22:00 Uhr gestartet
    case marathon          // Einzelsession ≥ 5 Minuten Dauer
    case hatTrick          // 3 Sessions an einem Kalendertag
    case loyalSoul         // Reinigungen an 30 verschiedenen Tagen
    case yearCompanion     // Reinigungen an 100 verschiedenen Tagen


    var id: String { rawValue }


    // MARK: Anzeige

    var displayName: String {
        switch self {
        case .firstClean:      return String(localized: "Erste Reinigung")
        case .sevenSessions:   return String(localized: "Frischling")
        case .thirtySessions:  return String(localized: "Routinier")
        case .hundredSessions: return String(localized: "Putzprofi")
        case .weekStreak:      return String(localized: "Wochenstreak")
        case .monthStreak:     return String(localized: "Monatsstreak")
        case .earlyBird:       return String(localized: "Frühaufsteher")
        case .nightOwl:        return String(localized: "Nachteule")
        case .marathon:        return String(localized: "Marathon")
        case .hatTrick:        return String(localized: "Hattrick")
        case .loyalSoul:       return String(localized: "Treue Seele")
        case .yearCompanion:   return String(localized: "Jahresbegleiter")
        }
    }

    var subtitle: String {
        switch self {
        case .firstClean:      return String(localized: "Deine erste abgeschlossene Reinigung.")
        case .sevenSessions:   return String(localized: "7 Reinigungen abgeschlossen.")
        case .thirtySessions:  return String(localized: "30 Reinigungen abgeschlossen.")
        case .hundredSessions: return String(localized: "100 Reinigungen abgeschlossen.")
        case .weekStreak:      return String(localized: "7 Tage in Folge gereinigt.")
        case .monthStreak:     return String(localized: "30 Tage in Folge gereinigt.")
        case .earlyBird:       return String(localized: "Reinigung vor 7 Uhr morgens gestartet.")
        case .nightOwl:        return String(localized: "Reinigung nach 22 Uhr gestartet.")
        case .marathon:        return String(localized: "Eine Session ≥ 5 Minuten.")
        case .hatTrick:        return String(localized: "3 Sessions an einem Tag.")
        case .loyalSoul:       return String(localized: "An 30 verschiedenen Tagen gereinigt.")
        case .yearCompanion:   return String(localized: "An 100 verschiedenen Tagen gereinigt.")
        }
    }

    /// SF-Symbol-Name für die Badge-Kachel.
    var iconName: String {
        switch self {
        case .firstClean:      return "sparkles"
        case .sevenSessions:   return "leaf.fill"
        case .thirtySessions:  return "star.fill"
        case .hundredSessions: return "trophy.fill"
        case .weekStreak:      return "flame.fill"
        case .monthStreak:     return "flame.circle.fill"
        case .earlyBird:       return "sunrise.fill"
        case .nightOwl:        return "moon.stars.fill"
        case .marathon:        return "figure.run"
        case .hatTrick:        return "3.circle.fill"
        case .loyalSoul:       return "heart.fill"
        case .yearCompanion:   return "calendar.badge.checkmark"
        }
    }
}


// MARK: - BadgeEvaluator

enum BadgeEvaluator {

    /// Gibt das Set aller Badges zurück, die mit dem aktuellen Session-
    /// Stand erreicht sind. Längste Streak wird zusätzlich übergeben,
    /// weil die Streak-Berechnung im StreakCalculator Freeze-Logik mit
    /// einbezieht — die wollen wir nicht hier doppeln.
    ///
    /// Der Caller (z.B. `MainWindowViewModel.cleanupAfterCleaning`)
    /// vergleicht das Ergebnis mit `AppSettings.unlockedBadges` und
    /// schreibt neu erreichte mit dem heutigen Datum als „erstes Mal".
    static func evaluate(
        sessions: [CleaningSession],
        longestStreak: Int,
        calendar: Calendar = .current
    ) -> Set<Badge> {
        let completed = sessions.filter { $0.completed }
        guard !completed.isEmpty else { return [] }

        var unlocked: Set<Badge> = []

        let count = completed.count
        if count >= 1   { unlocked.insert(.firstClean) }
        if count >= 7   { unlocked.insert(.sevenSessions) }
        if count >= 30  { unlocked.insert(.thirtySessions) }
        if count >= 100 { unlocked.insert(.hundredSessions) }

        if longestStreak >= 7  { unlocked.insert(.weekStreak) }
        if longestStreak >= 30 { unlocked.insert(.monthStreak) }

        // Zeit-basierte Badges: einmal über alle Sessions iterieren
        let calendarRef = calendar
        for session in completed {
            let hour = calendarRef.component(.hour, from: session.startedAt)
            if hour < 7 { unlocked.insert(.earlyBird) }
            if hour >= 22 { unlocked.insert(.nightOwl) }
            if session.duration >= 300 { unlocked.insert(.marathon) }
        }

        // Hattrick: irgendein Kalendertag mit ≥ 3 Sessions
        let dayCounts = Dictionary(
            grouping: completed,
            by: { calendar.startOfDay(for: $0.startedAt) }
        ).mapValues(\.count)
        if dayCounts.values.contains(where: { $0 >= 3 }) {
            unlocked.insert(.hatTrick)
        }

        // Verschiedene Tage gesamt
        let distinctDays = dayCounts.count
        if distinctDays >= 30  { unlocked.insert(.loyalSoul) }
        if distinctDays >= 100 { unlocked.insert(.yearCompanion) }

        return unlocked
    }
}
