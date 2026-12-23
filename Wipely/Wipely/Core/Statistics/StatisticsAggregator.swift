//
//  StatisticsAggregator.swift
//  Wipely › Core › Statistics
//
//  Reine Aggregations-Funktionen über `[CleaningSession]`. Keine
//  SwiftData-Abhängigkeit: arbeitet auf einer in-Memory-Liste, damit
//  jede UI-Schicht (Year-in-Review, Statistik-Window, Mock-Tests)
//  dasselbe nutzen kann.
//
//  PRINZIPIEN
//  - Pure Functions: gleiche Inputs → gleiche Outputs, keine Side-Effects.
//  - Calendar-injizierbar (Default `.current`), damit Tests Sonntag-vs-
//    Montag-Wochenstart deterministisch durchspielen können.
//  - Filter `completed == true` als gemeinsame Vorverarbeitung — abgebrochene
//    Sessions sind keine Reinigungen.
//

import Foundation


/// Ein Tages-Bucket für die Heatmap. `count` = Anzahl abgeschlossener
/// Sessions an diesem Tag, `totalDuration` = Summe der Session-Dauern.
struct DayBucket: Equatable, Sendable {
    let day: Date           // immer auf 00:00 lokale Zeit normalisiert
    let count: Int
    let totalDuration: TimeInterval
}


/// Ein Preset-Histogram-Eintrag. Für die Donut-Chart der Verteilung.
struct PresetBucket: Equatable, Identifiable, Sendable {
    var id: String { presetRawValue }
    let presetRawValue: String
    let count: Int
}


/// Aggregierte Übersichts-Stats über einen frei wählbaren Zeitraum.
/// Reines Daten-Struct — UI-Code formatiert Zahlen + lokalisiert.
struct StatisticsSnapshot: Equatable, Sendable {
    let totalSessions: Int
    let totalDuration: TimeInterval
    let averageSessionsPerWeek: Double
    let mostUsedPreset: String?
    let longestSessionDuration: TimeInterval
    let presetDistribution: [PresetBucket]   // sortiert absteigend nach count
    let dayBuckets: [DayBucket]              // sortiert aufsteigend nach day
    let trendDeltaPercent: Double?           // diese vs. letzte Woche, nil wenn nicht berechenbar

    static let empty = StatisticsSnapshot(
        totalSessions: 0,
        totalDuration: 0,
        averageSessionsPerWeek: 0,
        mostUsedPreset: nil,
        longestSessionDuration: 0,
        presetDistribution: [],
        dayBuckets: [],
        trendDeltaPercent: nil
    )
}


enum StatisticsAggregator {

    /// Hauptfunktion: aggregiert alle abgeschlossenen Sessions zu einem
    /// `StatisticsSnapshot`. Der `windowStart`/`windowEnd`-Bereich filtert
    /// optional auf einen Teilausschnitt — nil = alle Zeiten.
    ///
    /// - Parameters:
    ///   - sessions: alle Sessions (auch incomplete) — wir filtern intern.
    ///   - windowStart/windowEnd: optionaler Filter-Range. Beide nil = all-time.
    ///   - calendar: für Wochen-/Tages-Bucketing (Default `.current`).
    ///   - now: Referenz-Zeit (für Trend-Berechnung). Default `.now`.
    static func compute(
        from sessions: [CleaningSession],
        windowStart: Date? = nil,
        windowEnd: Date? = nil,
        calendar: Calendar = .current,
        now: Date = .now
    ) -> StatisticsSnapshot {
        let completed = sessions.filter { $0.completed }
        let inWindow = completed.filter { session in
            if let start = windowStart, session.startedAt < start { return false }
            if let end = windowEnd, session.startedAt > end { return false }
            return true
        }

        guard !inWindow.isEmpty else { return .empty }

        let totalSessions = inWindow.count
        let totalDuration = inWindow.reduce(0) { $0 + $1.duration }
        let longest = inWindow.map(\.duration).max() ?? 0

        // Preset-Histogram
        let presetCounts = Dictionary(grouping: inWindow, by: \.preset)
            .mapValues(\.count)
        let distribution = presetCounts
            .map { PresetBucket(presetRawValue: $0.key, count: $0.value) }
            .sorted { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.presetRawValue < rhs.presetRawValue
            }
        let mostUsed = distribution.first?.presetRawValue

        // Tages-Buckets für Heatmap. Wir gruppieren nach Mitternacht-
        // normalisiertem Tag (lokale Zeit), damit Sessions kurz vor und
        // nach Mitternacht in den richtigen Tag fallen.
        let dayGroups = Dictionary(grouping: inWindow) { session -> Date in
            calendar.startOfDay(for: session.startedAt)
        }
        let dayBuckets = dayGroups
            .map { (day, sessions) in
                DayBucket(
                    day: day,
                    count: sessions.count,
                    totalDuration: sessions.reduce(0) { $0 + $1.duration }
                )
            }
            .sorted { $0.day < $1.day }

        // Wochen-Durchschnitt: Anzahl Sessions / Anzahl Wochen im Datenraum.
        // Nimmt frühestes Session-Datum als Anker, Referenz-Zeit als End.
        let weeks = weeksBetween(
            from: inWindow.map(\.startedAt).min() ?? now,
            to: now,
            calendar: calendar
        )
        let avgPerWeek = weeks > 0 ? Double(totalSessions) / Double(weeks) : Double(totalSessions)

        // Trend: diese Woche vs. letzte Woche
        let trend = weeklyTrend(buckets: dayBuckets, calendar: calendar, now: now)

        return StatisticsSnapshot(
            totalSessions: totalSessions,
            totalDuration: totalDuration,
            averageSessionsPerWeek: avgPerWeek,
            mostUsedPreset: mostUsed,
            longestSessionDuration: longest,
            presetDistribution: distribution,
            dayBuckets: dayBuckets,
            trendDeltaPercent: trend
        )
    }


    // MARK: - Helpers

    /// Anzahl ganzer Wochen zwischen zwei Daten — minimum 1, damit der
    /// Wochen-Durchschnitt bei kurzen Zeiträumen nicht ins Unendliche kippt.
    private static func weeksBetween(from: Date, to: Date, calendar: Calendar) -> Int {
        let diff = calendar.dateComponents([.weekOfYear], from: from, to: to).weekOfYear ?? 0
        return max(1, diff)
    }

    /// Gibt die prozentuale Veränderung der aktuellen vs. der vorherigen
    /// Kalenderwoche zurück. Nil, wenn die Vorwoche keine Sessions hatte
    /// (Division-by-Zero — wir wollen keine fake-100%-Anstiege).
    private static func weeklyTrend(
        buckets: [DayBucket],
        calendar: Calendar,
        now: Date
    ) -> Double? {
        let currentWeek = calendar.component(.weekOfYear, from: now)
        let currentYear = calendar.component(.yearForWeekOfYear, from: now)

        // Letzte Woche: now − 7 Tage
        guard let lastWeekRef = calendar.date(byAdding: .day, value: -7, to: now) else { return nil }
        let lastWeek = calendar.component(.weekOfYear, from: lastWeekRef)
        let lastYear = calendar.component(.yearForWeekOfYear, from: lastWeekRef)

        var thisCount = 0
        var lastCount = 0
        for bucket in buckets {
            let bw = calendar.component(.weekOfYear, from: bucket.day)
            let by = calendar.component(.yearForWeekOfYear, from: bucket.day)
            if bw == currentWeek && by == currentYear { thisCount += bucket.count }
            if bw == lastWeek && by == lastYear { lastCount += bucket.count }
        }

        guard lastCount > 0 else { return nil }
        return (Double(thisCount) - Double(lastCount)) / Double(lastCount) * 100.0
    }
}
