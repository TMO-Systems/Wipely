//
//  StatisticsViewModel.swift
//  Wipely › Features › Statistics
//
//  Bindet `CleaningSession`-Daten + `AppSettings` zu allem, was die
//  Statistik-View rendert: Aggregator-Snapshot, aktuelle Streak,
//  Badge-Status. Beim ersten Öffnen + nach jeder neuen Reinigung
//  rechnet sie alles neu durch und persistiert die ableitbaren Werte
//  (Longest-Streak, Frozen-Days, Freezes, Unlocked-Badges) in
//  `AppSettings`.
//

import Foundation
import os
import SwiftUI


@MainActor
@Observable
final class StatisticsViewModel {

    // MARK: Outputs für die View

    /// Filtered durch die aktuelle Zeitraum-Auswahl — befüllt Aggregate-
    /// Cards, Trend und Modus-Verteilung.
    private(set) var snapshot: StatisticsSnapshot = .empty

    /// All-time Tages-Buckets — nur für die 12-Wochen-Heatmap. Die
    /// Heatmap zeigt immer die letzten 12 Wochen unabhängig vom Filter,
    /// damit das Grid optisch konsistent bleibt.
    private(set) var heatmapBuckets: [DayBucket] = []

    private(set) var streak: StreakResult = StreakResult(current: 0, longest: 0, newlyConsumedFreezes: [])
    private(set) var unlockedBadges: Set<Badge> = []
    /// Datums-Map: wann wurde welches Badge erstmals freigeschaltet.
    /// Quelle ist `AppSettings.unlockedBadges` — wir spiegeln das hier,
    /// damit die View per `@Bindable`-Pfad bequem darauf zugreifen kann.
    private(set) var unlockedAt: [Badge: Date] = [:]


    // MARK: Recompute

    /// Liest alle Sessions aus dem Store, ruft Aggregator + Streak + Badge-
    /// Evaluation auf und schreibt die abgeleiteten Werte zurück in
    /// `AppSettings`. Idempotent — kann beliebig oft aufgerufen werden.
    ///
    /// - Parameter timeRange: Filter für die Aggregate-Cards + Donut +
    ///   Trend. Heatmap und Streak sind davon unberührt (immer all-time
    ///   bzw. heute-relativ).
    func refresh(
        sessions: [CleaningSession],
        settings: AppSettings,
        timeRange: StatisticsTimeRange = .allTime,
        calendar: Calendar = .current
    ) {
        let now = Date()

        // 1. Streak (mit Freeze-Auto-Einlösung)
        let result = StreakCalculator.compute(
            from: sessions,
            today: now,
            previouslyFrozen: settings.streakFrozenDays,
            freezesAvailable: settings.streakFreezesAvailable,
            calendar: calendar
        )
        self.streak = result

        // Persistenz: neue Frozen-Days übernehmen + Freeze-Counter senken.
        // Den Batch zusätzlich in `lastAutoFreezeBatch` speichern, damit
        // der Settings-„Rückgängig"-Button weiß, was zu de-freezen ist.
        if !result.newlyConsumedFreezes.isEmpty {
            settings.streakFrozenDays.append(contentsOf: result.newlyConsumedFreezes)
            settings.streakFreezesAvailable = max(
                0,
                settings.streakFreezesAvailable - result.newlyConsumedFreezes.count
            )
            settings.lastAutoFreezeBatch = result.newlyConsumedFreezes
            settings.lastAutoFreezeAppliedAt = now
            WipelyLogger.app.info(
                "Streak-Freeze automatisch eingelöst: \(result.newlyConsumedFreezes.count, privacy: .public) Tage"
            )
        }

        // Längste Streak in den Settings-Rekord nachziehen
        if result.longest > settings.longestStreakEver {
            settings.longestStreakEver = result.longest
        }

        // Earn-Logik: Freezes pro 7 Streak-Tage, gedeckelt bei 2.
        let earned = StreakCalculator.freezesEarned(for: result.current)
        let alreadyHave = settings.streakFreezesAvailable
        if earned > alreadyHave {
            settings.streakFreezesAvailable = earned
        }

        // 2. Aggregator (Zeitraum-gefiltert für Cards/Donut/Trend)
        self.snapshot = StatisticsAggregator.compute(
            from: sessions,
            windowStart: timeRange.windowStart(now: now, calendar: calendar),
            calendar: calendar,
            now: now
        )

        // 2b. All-time Tages-Buckets für die Heatmap (unabhängig vom
        // Filter, damit das 12-Wochen-Grid immer konsistent aussieht).
        // Wir berechnen nur die Buckets — die anderen Felder werfen wir weg.
        self.heatmapBuckets = StatisticsAggregator.compute(
            from: sessions,
            calendar: calendar,
            now: now
        ).dayBuckets

        // 3. Badges
        let unlocked = BadgeEvaluator.evaluate(
            sessions: sessions,
            longestStreak: max(result.longest, settings.longestStreakEver),
            calendar: calendar
        )
        self.unlockedBadges = unlocked

        // Persistenz: neu erreichte Badges mit „heute" stempeln, alte
        // Datums-Stempel beibehalten.
        var stamps = settings.unlockedBadges
        var changed = false
        for badge in unlocked where stamps[badge.rawValue] == nil {
            stamps[badge.rawValue] = now
            changed = true
            WipelyLogger.app.info(
                "Badge freigeschaltet: \(badge.rawValue, privacy: .public)"
            )
        }
        if changed {
            settings.unlockedBadges = stamps
        }

        // unlockedAt-Mapping für die View (raw → enum)
        var mapping: [Badge: Date] = [:]
        for (raw, date) in stamps {
            if let badge = Badge(rawValue: raw) {
                mapping[badge] = date
            }
        }
        self.unlockedAt = mapping
    }


    // MARK: - Manuelles Freeze-Undo

    /// Macht den letzten Auto-Freeze-Batch rückgängig: entfernt die
    /// gefrosteten Tage aus `streakFrozenDays`, gibt die verbrauchten
    /// Freezes zurück, und ruft `refresh(...)` auf, damit Streak und
    /// Badges sofort den korrigierten Stand zeigen. No-op, wenn nichts
    /// rückgängig zu machen ist.
    func undoLastAutoFreeze(sessions: [CleaningSession], settings: AppSettings, calendar: Calendar = .current) {
        guard !settings.lastAutoFreezeBatch.isEmpty else { return }

        let batch = settings.lastAutoFreezeBatch
        let batchSet = Set(batch.map { calendar.startOfDay(for: $0) })

        // Aus persistierten Frozen-Days nur die Batch-Einträge entfernen,
        // andere (z.B. ältere manuelle Frozen-Days) bleiben drin.
        settings.streakFrozenDays = settings.streakFrozenDays.filter {
            !batchSet.contains(calendar.startOfDay(for: $0))
        }
        settings.streakFreezesAvailable += batch.count
        settings.lastAutoFreezeBatch = []
        settings.lastAutoFreezeAppliedAt = nil

        WipelyLogger.app.info(
            "Streak-Freeze rückgängig gemacht: \(batch.count, privacy: .public) Tage"
        )

        // Frischer Refresh — die View bekommt sofort die korrigierten
        // Werte zu sehen (eventuell jetzt gebrochene Streak).
        refresh(sessions: sessions, settings: settings, calendar: calendar)
    }
}
