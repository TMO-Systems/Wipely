//
//  QuickCleanViewModel.swift
//  Wipely › Features › Cleaning › QuickClean
//
//  Timer- und State-Logik der Schnellreinigung. Wird vom MainWindowViewModel
//  besessen und dem LiquidGlassOverlayView als Observable-Objekt übergeben.
//
//  STATE-MACHINE
//      idle → (start) → running → (timer ende oder stop) → finished
//      finished → (reset) → idle
//
//  TIMER-IMPLEMENTIERUNG
//  Wir nutzen Foundation's `Timer.scheduledTimer` statt Swift's Task.sleep.
//  Gründe: Timer ist battle-tested seit OS X 10.0, hat stabile Lifecycle-
//  Semantik (invalidate ist synchron), und spielt mit Swift's @Observable +
//  @MainActor deutlich verlässlicher zusammen als Task-basierte Timer-
//  Schleifen (die unter Swift 6 strict concurrency zu Crashes im Testlauf
//  führen können).
//
//  @OBSERVABLE
//  Alle stored properties reactive. Der Overlay-View rendert sich bei jeder
//  Änderung neu.
//

import Foundation
import os


@MainActor
@Observable
final class QuickCleanViewModel {

    /// Lebenszyklus-Phasen einer Schnellreinigung.
    enum State: Equatable {
        case idle
        case running
        case finished
    }


    // MARK: Observable State

    private(set) var state: State = .idle
    private(set) var remaining: TimeInterval = 0
    private(set) var totalDuration: TimeInterval = 0

    /// Zeitpunkt, zu dem die aktuelle (oder letzte) Reinigung gestartet wurde.
    /// Wird in MainWindowViewModel beim Cleanup in die CleaningSession geschrieben.
    private(set) var startedAt: Date?

    /// Abgerundete ganze Sekunden für den Countdown-Display.
    /// `ceil`, damit "60" angezeigt bleibt, solange noch mindestens eine
    /// Sekunde Rest ist.
    var remainingSeconds: Int {
        Int(ceil(remaining))
    }

    /// Fortschritt 0.0 ... 1.0 für spätere Progress-UIs.
    var progress: Double {
        guard totalDuration > 0 else { return 0 }
        return 1.0 - (remaining / totalDuration)
    }


    // MARK: - Internes

    private var onFinished: (@MainActor () -> Void)?
    private var timer: Timer?


    // MARK: - Public API

    /// Startet einen Countdown über `duration` Sekunden.
    /// - Parameter onFinished: Wird aufgerufen, wenn der Timer NATÜRLICH
    ///   abläuft. NICHT aufgerufen bei manuellem `stop()`.
    func start(duration: TimeInterval, onFinished: @escaping @MainActor () -> Void) {
        guard state == .idle || state == .finished else {
            WipelyLogger.ui.error(
                "QuickClean.start ignoriert: state=\(String(describing: self.state), privacy: .public)"
            )
            return
        }

        self.state = .running
        self.totalDuration = duration
        self.remaining = duration
        self.startedAt = Date()
        self.onFinished = onFinished

        // Timer.scheduledTimer schedules auf dem aktuellen RunLoop im
        // `.default`-Mode. Da wir auf MainActor sind, ist das der
        // Main-RunLoop — Timer fires im Main-Thread.
        //
        // Swift 6 Concurrency: Die Closure ist nominell @Sendable, aber
        // wir wissen per Scheduling-Contract, dass sie auf Main läuft.
        // MainActor.assumeIsolated macht den Kontext-Wechsel explizit.
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tick()
            }
        }

        WipelyLogger.ui.info("QuickClean gestartet (\(Int(duration), privacy: .public)s)")
    }

    /// Bricht den Timer vorzeitig ab (z.B. via Ladekabel-Zyklus).
    /// State wechselt zu .finished, aber onFinished wird NICHT aufgerufen.
    func stop() {
        guard state == .running else { return }

        timer?.invalidate()
        timer = nil
        onFinished = nil
        state = .finished

        WipelyLogger.ui.info(
            "QuickClean manuell gestoppt (bei \(Int(self.remaining), privacy: .public)s verbleibend)"
        )
    }

    /// Setzt zurück auf idle. Nach finished aufzurufen, bevor wir einen
    /// neuen Durchlauf starten.
    func reset() {
        state = .idle
        remaining = 0
        totalDuration = 0
        startedAt = nil
    }


    // MARK: - Private

    /// Einzelner Timer-Tick. Läuft auf Main-Thread (durch Timer-Scheduling
    /// und MainActor.assumeIsolated im Callback).
    private func tick() {
        // Dekrementieren
        remaining = max(0, remaining - 0.1)

        // Bei 0 angekommen → Cleanup und Callback
        if remaining <= 0 {
            timer?.invalidate()
            timer = nil
            state = .finished

            // Callback lokalisieren und AUF JEDEN FALL ausführen,
            // dann Property nullen. Reihenfolge ist wichtig, damit
            // Callbacks nicht doppelt gecallt werden können.
            let callback = onFinished
            onFinished = nil
            callback?()
        }
    }
}
