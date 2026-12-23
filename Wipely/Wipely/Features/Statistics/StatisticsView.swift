//
//  StatisticsView.swift
//  Wipely › Features › Statistics
//
//  Statistik-Fenster. Zeigt:
//    - Aggregat-Karten (Sessions, Gesamtzeit, Lieblings-Modus, längste)
//    - Wochen-Trend (Δ % zur Vorwoche)
//    - GitHub-Style Heatmap der letzten 12 Wochen (Mint-Intensität)
//    - Preset-Verteilung als Donut (Swift Charts)
//    - Streak-Box mit aktueller / längster Streak + Freeze-Counter
//    - Badge-Grid (12 Badges, locked vs. unlocked mit Datum)
//

import SwiftUI
import SwiftData
import Charts


struct StatisticsView: View {

    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext

    /// Theme-getriebene Accent-Farbe. Wird vom Environment geliefert
    /// und wechselt live beim Theme-Switch.
    @Environment(\.wipelyAccent) private var accent

    @Query(sort: \CleaningSession.startedAt, order: .reverse)
    private var sessions: [CleaningSession]

    @State private var viewModel = StatisticsViewModel()

    /// Aktuelle Zeitraum-Auswahl. Filter-relevant für Aggregate-Cards,
    /// Modus-Verteilung und Trend. Default: `.last30Days` — typischer
    /// Wert für „Recent activity" in Stats-Apps.
    @State private var timeRange: StatisticsTimeRange = .last30Days

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: WipelySpacing.l) {
                header
                streakSection

                timeRangePicker
                aggregateGrid
                heatmapSection
                presetDistributionSection
                badgesSection
            }
            .padding(WipelySpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minWidth: 720, minHeight: 600)
        .navigationTitle("Statistiken")
        .onAppear { refreshAll() }
        .onChange(of: sessions.count) { _, _ in refreshAll() }
        .onChange(of: timeRange) { _, _ in
            refreshAll()
        }
    }


    /// Zentraler Refresh-Helper. Bündelt das ViewModel-Update mit dem
    /// aktuellen `timeRange`, sodass alle Trigger (onAppear,
    /// Sessions-Count-Change, Range-Change) konsistent durchlaufen.
    private func refreshAll() {
        viewModel.refresh(sessions: sessions, settings: settings, timeRange: timeRange)
    }


    // MARK: - Zeitraum-Picker

    private var timeRangePicker: some View {
        HStack(spacing: WipelySpacing.s) {
            Text("Zeitraum:")
                .font(.callout)
                .foregroundStyle(.secondary)

            Picker("Zeitraum", selection: $timeRange) {
                ForEach(StatisticsTimeRange.allCases) { range in
                    Text(range.displayName).tag(range)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel("Zeitraum-Filter")
        }
    }


    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: WipelySpacing.s) {
            Text("Statistiken")
                .font(.largeTitle.weight(.semibold))
            Text("Deine Reinigungs-Routine in Zahlen.")
                .font(.title3)
                .foregroundStyle(.secondary)
        }
    }


    // MARK: - Streak

    private var streakSection: some View {
        VStack(alignment: .leading, spacing: WipelySpacing.s) {
            HStack(spacing: WipelySpacing.m) {
                StatisticCard(
                    icon: "flame.fill",
                    title: String(localized: "Aktuelle Streak"),
                    value: "\(viewModel.streak.current)",
                    subtitle: String(localized: "Tage in Folge"),
                    accent: accent
                )
                StatisticCard(
                    icon: "trophy.fill",
                    title: String(localized: "Längste Streak"),
                    value: "\(viewModel.streak.longest)",
                    subtitle: String(localized: "Tage am Stück"),
                    accent: accent
                )
                StatisticCard(
                    icon: "snowflake",
                    title: String(localized: "Freezes"),
                    value: "\(settings.streakFreezesAvailable)",
                    subtitle: String(localized: "Zum Streak-Retten"),
                    accent: accent
                )
            }

            if let undoBanner = autoFreezeUndoBanner {
                undoBanner
            }
        }
    }


    /// Zeitfenster, in dem der „Rückgängig"-Button für Auto-Freezes
    /// sichtbar bleibt. Eine Woche fühlt sich ehrlich an: ältere
    /// Einlösungen hat der User implizit akzeptiert, indem er sie
    /// nicht zurückgenommen hat.
    private static let autoFreezeUndoWindow: TimeInterval = 7 * 24 * 3600

    /// Zeigt einen Hinweis-Banner mit „Rückgängig"-Button, wenn in den
    /// letzten 7 Tagen ein Auto-Freeze eingelöst wurde. Nil, wenn nichts
    /// rückgängig zu machen ist (entweder keine Auto-Einlösung oder schon
    /// zu lange her).
    private var autoFreezeUndoBanner: AnyView? {
        guard !settings.lastAutoFreezeBatch.isEmpty,
              let appliedAt = settings.lastAutoFreezeAppliedAt,
              Date().timeIntervalSince(appliedAt) < Self.autoFreezeUndoWindow
        else { return nil }

        let count = settings.lastAutoFreezeBatch.count
        // Singular/Plural als zwei separate lokalisierte Strings, damit
        // Übersetzer:innen pro Sprache eigene Formen wählen können
        // (Französisch z.B. anderes Verb-Numerus als Deutsch).
        let message: String = count == 1
            ? String(localized: "Wir haben \(count) Freeze eingelöst, um deine Streak zu retten.")
            : String(localized: "Wir haben \(count) Freezes eingelöst, um deine Streak zu retten.")

        return AnyView(
            HStack(spacing: WipelySpacing.s) {
                Image(systemName: "snowflake")
                    .foregroundStyle(accent)
                Text(message)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: WipelySpacing.s)
                Button("Rückgängig") {
                    viewModel.undoLastAutoFreeze(sessions: sessions, settings: settings)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(WipelySpacing.m)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(accent.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(accent.opacity(0.22), lineWidth: 1)
            )
        )
    }


    // MARK: - Aggregate-Grid

    private var aggregateGrid: some View {
        VStack(alignment: .leading, spacing: WipelySpacing.m) {
            Text("Übersicht")
                .font(.title2.weight(.semibold))

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: WipelySpacing.m), count: 2),
                spacing: WipelySpacing.m
            ) {
                StatisticCard(
                    icon: "checkmark.seal.fill",
                    title: String(localized: "Sessions gesamt"),
                    value: "\(viewModel.snapshot.totalSessions)",
                    subtitle: trendText,
                    accent: accent
                )
                StatisticCard(
                    icon: "clock.fill",
                    title: String(localized: "Gesamt-Zeit"),
                    value: durationString(viewModel.snapshot.totalDuration),
                    subtitle: nil,
                    accent: accent
                )
                StatisticCard(
                    icon: "star.circle.fill",
                    title: String(localized: "Ø pro Woche"),
                    value: String(format: "%.1f", viewModel.snapshot.averageSessionsPerWeek),
                    subtitle: String(localized: "Sessions"),
                    accent: accent
                )
                StatisticCard(
                    icon: "stopwatch.fill",
                    title: String(localized: "Längste Session"),
                    value: durationString(viewModel.snapshot.longestSessionDuration),
                    subtitle: nil,
                    accent: accent
                )
            }
        }
    }


    // MARK: - Heatmap

    private var heatmapSection: some View {
        VStack(alignment: .leading, spacing: WipelySpacing.s) {
            Text("Letzte 12 Wochen")
                .font(.title2.weight(.semibold))
            // Heatmap nutzt all-time Buckets, damit das Grid auch bei
            // engerem Zeitraum-Filter (z.B. „Letzte 30 Tage") die volle
            // 12-Wochen-Visualisierung zeigt.
            HeatmapGrid(
                buckets: viewModel.heatmapBuckets,
                allSessions: sessions
            )
        }
    }


    // MARK: - Preset-Verteilung

    private var presetDistributionSection: some View {
        VStack(alignment: .leading, spacing: WipelySpacing.s) {
            Text("Modus-Verteilung")
                .font(.title2.weight(.semibold))

            if viewModel.snapshot.presetDistribution.isEmpty {
                Text("Noch keine Daten.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                Chart(viewModel.snapshot.presetDistribution) { bucket in
                    SectorMark(
                        angle: .value("Sessions", bucket.count),
                        innerRadius: .ratio(0.55),
                        angularInset: 1.5
                    )
                    .foregroundStyle(by: .value("Modus", presetLabel(bucket.presetRawValue)))
                }
                .frame(height: 220)
            }
        }
    }


    // MARK: - Badges

    private var badgesSection: some View {
        VStack(alignment: .leading, spacing: WipelySpacing.s) {
            Text("Badges")
                .font(.title2.weight(.semibold))
            Text("\(viewModel.unlockedBadges.count) von \(Badge.allCases.count) freigeschaltet")
                .font(.caption)
                .foregroundStyle(.secondary)

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: WipelySpacing.m), count: 3),
                spacing: WipelySpacing.m
            ) {
                ForEach(Badge.allCases) { badge in
                    BadgeCard(
                        badge: badge,
                        isUnlocked: viewModel.unlockedBadges.contains(badge),
                        unlockedAt: viewModel.unlockedAt[badge]
                    )
                }
            }
        }
    }


    // MARK: - Helpers

    private var trendText: String? {
        guard let delta = viewModel.snapshot.trendDeltaPercent else { return nil }
        let arrow = delta >= 0 ? "▲" : "▼"
        return String(format: "%@ %.0f %% vs. Vorwoche", arrow, abs(delta))
    }

    private func durationString(_ seconds: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.allowedUnits = [.hour, .minute, .second]
        formatter.maximumUnitCount = 2
        return formatter.string(from: seconds) ?? "0 s"
    }

    /// Beschriftet einen Preset-Raw-String menschenlesbar. Für die drei
    /// bekannten Built-Ins liefern wir lokalisierte Namen; alles andere
    /// ist bereits ein freier User-Name (kommt seit M5 vom Preset-Editor)
    /// und wird unverändert angezeigt.
    private func presetLabel(_ raw: String) -> String {
        switch raw {
        case "quickClean": return String(localized: "Schnellreinigung")
        case "fullClean":  return String(localized: "Rundum-Pflege")
        case "infinite":   return String(localized: "Unendlichkeit")
        default:           return raw
        }
    }
}


// MARK: - StatisticCard

private struct StatisticCard: View {
    let icon: String
    let title: String
    let value: String
    let subtitle: String?
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: WipelySpacing.s) {
            HStack(spacing: WipelySpacing.s) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(accent)
                Text(title)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.system(size: 32, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(WipelySpacing.m)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(WipelyColors.warmGray.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(WipelyColors.warmGray.opacity(0.18), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title). \(value). \(subtitle ?? "")")
    }
}


// MARK: - HeatmapGrid

/// Dezentes 7×12-Grid (Wochentage × letzte 12 Wochen) mit Mint-Tönen
/// nach Session-Anzahl pro Tag. Inspiriert von GitHub's Contribution-Graph.
/// Klick auf eine Zelle öffnet ein Popover mit dem Tagesdetail.
private struct HeatmapGrid: View {

    let buckets: [DayBucket]
    let allSessions: [CleaningSession]

    @Environment(\.wipelyAccent) private var accent

    /// Aktuell ausgewählter Tag (für Popover-Anker). Nil = kein Popover offen.
    @State private var selectedDay: Date?

    private var calendar: Calendar { .current }

    /// Map: startOfDay → DayBucket. Lookup ist O(1).
    private var bucketMap: [Date: DayBucket] {
        Dictionary(uniqueKeysWithValues: buckets.map { ($0.day, $0) })
    }

    /// Maximaler Count im Datensatz, für die Intensity-Skalierung.
    /// Mindestens 1, damit wir nicht durch Null teilen.
    private var maxCount: Int {
        max(1, buckets.map(\.count).max() ?? 1)
    }

    var body: some View {
        let columns = 12  // 12 Wochen
        let today = calendar.startOfDay(for: .now)

        // Wir starten 12*7 - 1 Tage in der Vergangenheit und gehen
        // tageweise vorwärts bis heute. Spalte = Wochenindex (0..11),
        // Zeile = Wochentag (0 = Montag).
        let startDate = calendar.date(byAdding: .day, value: -((columns * 7) - 1), to: today) ?? today

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                ForEach(0..<columns, id: \.self) { col in
                    VStack(spacing: 4) {
                        ForEach(0..<7, id: \.self) { row in
                            let day = day(for: col, row: row, start: startDate)
                            HeatmapCell(
                                day: day,
                                bucket: bucketMap[day],
                                maxCount: maxCount,
                                isFuture: day > today
                            ) {
                                selectedDay = day
                            }
                            .popover(
                                isPresented: Binding(
                                    get: { selectedDay == day },
                                    set: { if !$0 { selectedDay = nil } }
                                ),
                                arrowEdge: .top
                            ) {
                                HeatmapDayDetail(
                                    day: day,
                                    sessions: sessionsForDay(day)
                                )
                            }
                        }
                    }
                }
            }
            HStack(spacing: WipelySpacing.s) {
                Text("Weniger")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                ForEach(0..<5, id: \.self) { intensity in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(accent.opacity(Double(intensity) * 0.22 + 0.08))
                        .frame(width: 12, height: 12)
                }
                Text("Mehr")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func day(for column: Int, row: Int, start: Date) -> Date {
        let offset = column * 7 + row
        return calendar.date(byAdding: .day, value: offset, to: start) ?? start
    }

    /// Gibt alle Sessions an einem konkreten Tag zurück, sortiert nach
    /// Startzeit. Für die Detail-Liste im Popover.
    private func sessionsForDay(_ day: Date) -> [CleaningSession] {
        let dayStart = calendar.startOfDay(for: day)
        return allSessions
            .filter { calendar.startOfDay(for: $0.startedAt) == dayStart && $0.completed }
            .sorted { $0.startedAt < $1.startedAt }
    }
}


private struct HeatmapCell: View {
    let day: Date
    let bucket: DayBucket?
    let maxCount: Int
    let isFuture: Bool
    let onTap: () -> Void

    @Environment(\.wipelyAccent) private var accent

    var body: some View {
        let count = bucket?.count ?? 0
        let intensity = Double(count) / Double(maxCount)
        let opacity = count == 0 ? 0.08 : 0.25 + intensity * 0.7

        Button(action: { if !isFuture { onTap() } }) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(isFuture ? Color.clear : accent.opacity(opacity))
                .overlay(
                    // Zukunftstage bekommen einen sehr dezenten Outline,
                    // damit das Grid optisch geschlossen wirkt, aber klar
                    // erkennbar ist, dass dort noch nichts passiert ist.
                    isFuture
                        ? RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .strokeBorder(WipelyColors.warmGray.opacity(0.15), lineWidth: 1)
                        : nil
                )
                .frame(width: 14, height: 14)
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        let dayString = formatter.string(from: day)
        let count = bucket?.count ?? 0
        if count == 0 {
            return String(localized: "\(dayString): keine Sessions")
        }
        return String(localized: "\(dayString): \(count) Sessions")
    }
}


/// Popover-Inhalt: Datum + Session-Liste eines Tages.
private struct HeatmapDayDetail: View {
    let day: Date
    let sessions: [CleaningSession]

    @Environment(\.wipelyAccent) private var accent

    var body: some View {
        VStack(alignment: .leading, spacing: WipelySpacing.s) {
            Text(formattedDay)
                .font(.headline)

            if sessions.isEmpty {
                Text("Keine Reinigung an diesem Tag.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                Text("\(sessions.count) Session(s)")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Divider()

                ForEach(sessions) { session in
                    HStack(spacing: WipelySpacing.s) {
                        Text(timeString(session.startedAt))
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(.secondary)
                        Text(session.preset)
                            .font(.callout)
                        Spacer(minLength: WipelySpacing.s)
                        Text(durationString(session.duration))
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(accent)
                    }
                }
            }
        }
        .padding(WipelySpacing.m)
        .frame(minWidth: 240, maxWidth: 320)
    }

    private var formattedDay: String {
        let f = DateFormatter()
        f.dateStyle = .full
        return f.string(from: day)
    }

    private func timeString(_ date: Date) -> String {
        let f = DateFormatter()
        f.timeStyle = .short
        return f.string(from: date)
    }

    private func durationString(_ seconds: TimeInterval) -> String {
        let f = DateComponentsFormatter()
        f.unitsStyle = .abbreviated
        f.allowedUnits = [.minute, .second]
        f.maximumUnitCount = 2
        return f.string(from: seconds) ?? "0 s"
    }
}


// MARK: - BadgeCard

private struct BadgeCard: View {
    let badge: Badge
    let isUnlocked: Bool
    let unlockedAt: Date?

    @Environment(\.wipelyAccent) private var accent

    var body: some View {
        VStack(spacing: WipelySpacing.s) {
            Image(systemName: badge.iconName)
                .font(.system(size: 32))
                .foregroundStyle(isUnlocked ? accent : Color.secondary.opacity(0.4))
                .frame(height: 40)

            Text(badge.displayName)
                .font(.headline)
                .foregroundStyle(isUnlocked ? .primary : .secondary)

            Text(badge.subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if isUnlocked, let date = unlockedAt {
                Text(unlockedDateString(date))
                    .font(.caption2)
                    .foregroundStyle(accent)
            } else {
                Text("Noch nicht erreicht")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(WipelySpacing.m)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isUnlocked ? accent.opacity(0.06) : WipelyColors.warmGray.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    isUnlocked ? accent.opacity(0.25) : WipelyColors.warmGray.opacity(0.18),
                    lineWidth: 1
                )
        )
        .opacity(isUnlocked ? 1.0 : 0.7)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            isUnlocked
                ? "\(badge.displayName), freigeschaltet. \(badge.subtitle)"
                : "\(badge.displayName), noch nicht freigeschaltet. \(badge.subtitle)"
        )
    }

    private func unlockedDateString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        return String(localized: "Freigeschaltet am \(formatter.string(from: date))")
    }
}
