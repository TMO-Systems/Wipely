//
//  StreakCalculator.swift
//  Wipely › Core › Statistics
//
//  Berechnet die aktuelle und längste Streak (aufeinanderfolgende Tage
//  mit ≥1 abgeschlossener Reinigung). Mit Freeze-Mechanik à la Duolingo:
//  ein verfügbarer Freeze rettet einen ausgelassenen Tag.
//
//  PURE FUNCTION
//  Input: Sessions + bereits eingelöste Frozen-Days. Output: aktuelle
//  Streak, längste Streak, neu eingelöste Frozen-Days. Keine Side-
//  Effects — der Caller (z.B. Statistik-View, MainWindow-onAppear)
//  schreibt das Ergebnis dann in `AppSettings`.
//
//  EARN-LOGIK
//  Pro 7 erreichten Streak-Tagen erhält der User einen Freeze, gedeckelt
//  bei 2 (kein Hoarden). Ist eigene Funktion `freezesEarned(for:)`,
//  damit die Settings-Schicht das nach jedem Streak-Update kalkulieren
//  und anwenden kann.
//

import Foundation


struct StreakResult: Equatable, Sendable {
    /// Aktuelle Streak in Tagen — 0, wenn heute und gestern keine Reinigung
    /// (und kein Freeze einsetzbar) statt fanden.
    let current: Int

    /// Längste je ermittelte Streak im übergebenen Datensatz.
    let longest: Int

    /// Frozen-Days, die in dieser Berechnung NEU eingelöst wurden. Der
    /// Caller addiert die zu `AppSettings.streakFrozenDays` und reduziert
    /// `streakFreezesAvailable` entsprechend.
    let newlyConsumedFreezes: [Date]
}


enum StreakCalculator {

    /// Berechnet die Streak rückwärts ab `today`. Tage ohne Sessions
    /// werden „gerettet", solange `freezesAvailable > 0` ist; jeder
    /// gerettete Tag verbraucht einen Freeze und landet im Result als
    /// `newlyConsumedFreezes`.
    ///
    /// Wir stoppen, sobald wir einen leeren Tag haben, für den kein
    /// Freeze mehr da ist. Bereits zuvor gefrozene Tage (aus
    /// `previouslyFrozen`) zählen wie ein normaler Reinigungs-Tag —
    /// sie wurden in einem früheren Lauf bereits bezahlt.
    static func compute(
        from sessions: [CleaningSession],
        today: Date = .now,
        previouslyFrozen: [Date] = [],
        freezesAvailable: Int = 0,
        calendar: Calendar = .current
    ) -> StreakResult {
        // Tag-Set aus echten Sessions bauen (nur completed).
        let sessionDays: Set<Date> = Set(
            sessions
                .filter { $0.completed }
                .map { calendar.startOfDay(for: $0.startedAt) }
        )

        let frozenSet: Set<Date> = Set(previouslyFrozen.map { calendar.startOfDay(for: $0) })

        // Aktuelle Streak: rückwärts ab heute
        var current = 0
        var consumedHere: [Date] = []
        var freezesLeft = freezesAvailable
        var cursor = calendar.startOfDay(for: today)

        while true {
            if sessionDays.contains(cursor) || frozenSet.contains(cursor) {
                current += 1
            } else if freezesLeft > 0 {
                // Tag retten via Freeze-Einlösung
                consumedHere.append(cursor)
                freezesLeft -= 1
                current += 1
            } else {
                break
            }
            // Edge-Case: bei sehr alten Daten + vielen Freezes könnten
            // wir theoretisch ewig zurücklaufen. Wir kappen bei 365 Tagen
            // — mehr braucht keine UI je anzuzeigen.
            if current >= 365 { break }
            guard let next = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = next
        }

        // Längste Streak: alle Tag-Sets durchgehen, längste lückenlose
        // Sequenz finden. Frozen-Days sind hier mit-eingerechnet.
        let longest = computeLongest(
            sessionDays: sessionDays.union(frozenSet),
            calendar: calendar
        )

        return StreakResult(
            current: current,
            longest: max(longest, current),
            newlyConsumedFreezes: consumedHere
        )
    }


    /// Wie viele Freezes der User für die übergebene Streak verdient
    /// haben SOLLTE — ein Freeze pro vollen 7 Tagen, gedeckelt bei `cap`.
    /// Der Caller rechnet die Differenz zum bereits gewährten Stand und
    /// vergibt nur die neuen.
    static func freezesEarned(for currentStreak: Int, cap: Int = 2) -> Int {
        min(cap, currentStreak / 7)
    }


    // MARK: - Private

    /// Findet die längste lückenlose Tagesfolge in einem Set von Tagen.
    /// Komplexität O(n log n) durch sort, ausreichend für unsere
    /// Größenordnungen (max. mehrere hundert Tage).
    private static func computeLongest(sessionDays: Set<Date>, calendar: Calendar) -> Int {
        let sorted = sessionDays.sorted()
        guard !sorted.isEmpty else { return 0 }

        var longest = 1
        var current = 1
        for i in 1..<sorted.count {
            let prev = sorted[i - 1]
            let curr = sorted[i]
            let dayDiff = calendar.dateComponents([.day], from: prev, to: curr).day ?? 0
            if dayDiff == 1 {
                current += 1
                longest = max(longest, current)
            } else {
                current = 1
            }
        }
        return longest
    }
}
