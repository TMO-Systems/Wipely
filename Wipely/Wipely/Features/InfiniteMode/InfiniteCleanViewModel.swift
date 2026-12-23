//
//  InfiniteCleanViewModel.swift
//  Wipely › Features › InfiniteMode
//
//  ViewModel für den Unendlichkeits-Modus. Anders als QuickClean/FullClean
//  gibt es hier keinen ablaufenden Timer — die Reinigung läuft, bis der
//  User per Ladekabel-Zyklus oder Notfall-Power-Button abbricht.
//
//  STATE
//  Statt „phaseRemaining" halten wir „elapsed" — die verstrichene Zeit seit
//  Start. Wird per Timer-Tick alle 0.1 s aktualisiert. Das Overlay zeigt
//  das als HH:MM:SS an, nicht als Countdown.
//
//  ABBRUCH
//  Gibt es keinen `onFinished`-Callback — der Modus kennt kein natürliches
//  Ende. Der Aufrufer (MainWindowViewModel) verdrahtet den Abbruch
//  explizit über den Ladekabel-Zyklus-Monitor.
//

import Foundation
import os


@MainActor
@Observable
final class InfiniteCleanViewModel {

    enum State: Equatable {
        case idle
        case running
        case finished
    }


    // MARK: Observable State

    private(set) var state: State = .idle

    /// Verstrichene Zeit seit Start, in Sekunden.
    private(set) var elapsed: TimeInterval = 0

    /// Zeitpunkt, zu dem gestartet wurde (für Session-Log).
    private(set) var startedAt: Date?


    // MARK: Abgeleitet

    /// Formatierte Anzeige `H:MM:SS` (oder `M:SS` bis unter 1 Stunde).
    var elapsedDisplay: String {
        let total = Int(elapsed)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }


    // MARK: Internes

    private var timer: Timer?


    // MARK: Public API

    func start() {
        guard state == .idle || state == .finished else {
            WipelyLogger.ui.error("InfiniteClean.start ignoriert: state=\(String(describing: self.state), privacy: .public)")
            return
        }

        self.state = .running
        self.startedAt = Date()
        self.elapsed = 0

        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tick()
            }
        }

        WipelyLogger.ui.info("InfiniteClean gestartet")
    }

    func stop() {
        guard state == .running else { return }

        timer?.invalidate()
        timer = nil
        state = .finished

        WipelyLogger.ui.info(
            "InfiniteClean gestoppt nach \(Int(self.elapsed), privacy: .public)s"
        )
    }

    func reset() {
        state = .idle
        elapsed = 0
        startedAt = nil
    }


    // MARK: Private

    private func tick() {
        elapsed += 0.1
    }
}
