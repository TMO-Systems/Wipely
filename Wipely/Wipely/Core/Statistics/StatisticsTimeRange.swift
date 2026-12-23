//
//  StatisticsTimeRange.swift
//  Wipely › Core › Statistics
//
//  Definiert die wählbaren Zeiträume für das Statistik-Fenster und liefert
//  für jeden Bereich den passenden `windowStart`-Date, den der
//  `StatisticsAggregator` als Filter-Grenze konsumiert. `allTime` liefert
//  `nil`, was im Aggregator als „kein Filter" interpretiert wird.
//
//  PRINZIP
//  - Pure Funktion (`windowStart(now:calendar:)`), damit Tests deterministisch sind.
//  - Calendar-injizierbar (Default `.current`), für Zeitzonen-Robustheit.
//  - Default-Auswahl: `.last30Days` — entspricht dem typischen Stats-Fenster
//    in Apps wie Strava/Health/GitHub-Insights („Recent activity").
//

import Foundation


enum StatisticsTimeRange: String, CaseIterable, Identifiable, Sendable {

    case last30Days
    case last90Days
    case lastYear
    case allTime


    var id: String { rawValue }


    /// Lokalisierter Anzeigename für den Picker.
    var displayName: String {
        switch self {
        case .last30Days: return String(localized: "Letzte 30 Tage")
        case .last90Days: return String(localized: "Letzte 90 Tage")
        case .lastYear:   return String(localized: "Letztes Jahr")
        case .allTime:    return String(localized: "Alles")
        }
    }


    /// Untere Filter-Grenze als `Date`. Gibt `nil` für `.allTime` zurück
    /// — der Aggregator interpretiert nil als „keine Untergrenze".
    func windowStart(now: Date = .now, calendar: Calendar = .current) -> Date? {
        switch self {
        case .last30Days:
            return calendar.date(byAdding: .day, value: -30, to: now)
        case .last90Days:
            return calendar.date(byAdding: .day, value: -90, to: now)
        case .lastYear:
            return calendar.date(byAdding: .year, value: -1, to: now)
        case .allTime:
            return nil
        }
    }
}
