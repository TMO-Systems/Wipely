//
//  FullCleanViewModel.swift
//  Wipely › Features › Cleaning › FullClean
//
//  State-Machine für mehrphasige Reinigungs-Presets:
//    idle → running(phase 0) → running(phase 1) → ... → finished
//
//  Die Phasen werden als `[PhasePlan]` übergeben — Preset-abhängig, nicht
//  mehr hardgecoded auf Tastatur/Trackpad/Display. Jede Phase hat ein
//  `kind` (Phase-Enum) und eine eigene Dauer.
//
//  Ab M4-Preset-Editor (Phase-5 vorgezogen) kann der User beliebige
//  Phasen-Sequenzen konfigurieren. Dieser ViewModel weiß nichts über
//  SwiftData — er nimmt nur eine in sich konsistente Liste von
//  `PhasePlan`-Werten entgegen.
//
//  PHASENWECHSEL-CALLBACK
//  Der MainWindowViewModel braucht Bescheid, wenn die Phase wechselt, um
//  den Overlay-Mode umzuschalten (Liquid Glass → Pure Black bei Display).
//  Deshalb der `onPhaseChange`-Callback zusätzlich zu `onFinished`.
//

import Foundation
import SwiftUI     // für AccessibilityNotification
import os


/// Kompakter, SwiftData-unabhängiger Wert-Typ für eine einzelne Phase der
/// Reinigungs-Sequenz. Wird vom MainWindowViewModel aus UserPhaseStep-
/// Daten oder aus Built-In-Defaults zusammengebaut und hier verarbeitet.
struct PhasePlan: Equatable, Sendable {
    let kind: Phase
    let duration: TimeInterval
}


@MainActor
@Observable
final class FullCleanViewModel {

    enum State: Equatable {
        case idle
        case running
        case finished
    }


    // MARK: Observable State

    private(set) var state: State = .idle
    private(set) var currentPhase: Phase = .tastatur
    private(set) var currentPhaseIndex: Int = 0
    private(set) var totalPhaseCount: Int = 0

    /// Verbleibende Sekunden in der AKTUELLEN Phase.
    private(set) var phaseRemaining: TimeInterval = 0

    /// Dauer der aktuellen Phase (könnte Debug-override sein).
    private(set) var currentPhaseDuration: TimeInterval = 0

    /// Zeitpunkt, zu dem die gesamte Rundum-Pflege gestartet wurde.
    private(set) var startedAt: Date?

    /// Abgerundete Sekunden für den Overlay-Display.
    var phaseRemainingSeconds: Int {
        Int(ceil(phaseRemaining))
    }


    // MARK: - Internes

    private var onFinished: (@MainActor () -> Void)?
    private var onPhaseChange: (@MainActor (Phase) -> Void)?
    private var plans: [PhasePlan] = []
    private var timer: Timer?


    // MARK: - Public API

    /// Startet die Reinigung mit der übergebenen Phasen-Liste.
    /// - Parameters:
    ///   - plans: Mind. 1 Phase. Reihenfolge wird strikt eingehalten.
    ///   - onPhaseChange: Wird sofort beim Start und bei jedem Phasen-
    ///     Wechsel aufgerufen. Der MainWindowViewModel nutzt das, um den
    ///     Overlay-Mode umzuschalten.
    ///   - onFinished: Wird am natürlichen Ende aufgerufen. NICHT bei
    ///     manuellem stop().
    func start(
        plans: [PhasePlan],
        onPhaseChange: @escaping @MainActor (Phase) -> Void,
        onFinished: @escaping @MainActor () -> Void
    ) {
        guard state == .idle || state == .finished else {
            WipelyLogger.ui.error("FullClean.start ignoriert: state=\(String(describing: self.state), privacy: .public)")
            return
        }
        guard !plans.isEmpty else {
            WipelyLogger.ui.error("FullClean.start ignoriert: plans ist leer")
            return
        }

        self.state = .running
        self.startedAt = Date()
        self.plans = plans
        self.totalPhaseCount = plans.count
        self.currentPhaseIndex = 0
        self.onPhaseChange = onPhaseChange
        self.onFinished = onFinished

        beginPhase(at: 0)

        // Timer mit 0.1s-Tick wie bei QuickCleanViewModel.
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tick()
            }
        }

        let total = plans.reduce(0) { $0 + $1.duration }
        WipelyLogger.ui.info(
            "FullClean gestartet (gesamt \(Int(total), privacy: .public)s in \(plans.count, privacy: .public) Phasen)"
        )
    }

    /// Debug/Test-Convenience: nutzt die Default-Dauern aus dem Phase-Enum.
    /// Echte Verwendung aus dem MainWindowViewModel geht über die
    /// `plans:`-Variante mit geladenen UserPreset-Daten.
    func startWithDefaultPhases(
        phaseDurationProvider: @escaping (Phase) -> TimeInterval = { $0.duration },
        onPhaseChange: @escaping @MainActor (Phase) -> Void,
        onFinished: @escaping @MainActor () -> Void
    ) {
        let plans = Phase.allCases.map {
            PhasePlan(kind: $0, duration: phaseDurationProvider($0))
        }
        start(plans: plans, onPhaseChange: onPhaseChange, onFinished: onFinished)
    }

    /// Bricht die Rundum-Pflege vorzeitig ab. State geht auf .finished;
    /// onFinished wird NICHT aufgerufen (Aufrufer kümmert sich selbst).
    func stop() {
        guard state == .running else { return }

        timer?.invalidate()
        timer = nil
        onFinished = nil
        onPhaseChange = nil
        state = .finished

        WipelyLogger.ui.info(
            "FullClean manuell gestoppt (Phase \(self.currentPhase.rawValue, privacy: .public), \(Int(self.phaseRemaining), privacy: .public)s verbleibend)"
        )
    }

    /// Setzt zurück auf idle, bereit für den nächsten Start.
    func reset() {
        state = .idle
        currentPhase = .tastatur
        currentPhaseIndex = 0
        totalPhaseCount = 0
        phaseRemaining = 0
        currentPhaseDuration = 0
        startedAt = nil
        plans = []
    }


    // MARK: - Private Helpers

    private func beginPhase(at index: Int) {
        guard index < plans.count else {
            finishAll()
            return
        }

        let plan = plans[index]
        currentPhaseIndex = index
        currentPhase = plan.kind
        currentPhaseDuration = plan.duration
        phaseRemaining = currentPhaseDuration
        onPhaseChange?(plan.kind)

        // Accessibility: VoiceOver-User bekommen eine Sprach-Ansage beim
        // Phasen-Wechsel. 1-basierte Zählung („Phase 1 von 3").
        let announcement = String(
            localized: "Phase \(index + 1) von \(plans.count): \(plan.kind.displayName) reinigen"
        )
        AccessibilityNotification.Announcement(announcement).post()

        WipelyLogger.ui.info(
            "FullClean Phase \(index + 1, privacy: .public)/\(self.plans.count, privacy: .public): \(plan.kind.displayName, privacy: .public) (\(Int(self.currentPhaseDuration), privacy: .public)s)"
        )
    }

    private func tick() {
        phaseRemaining = max(0, phaseRemaining - 0.1)

        guard phaseRemaining <= 0 else { return }

        // Phase zu Ende: entweder nächste Phase oder alles fertig
        let next = currentPhaseIndex + 1
        if next < plans.count {
            beginPhase(at: next)
        } else {
            finishAll()
        }
    }

    private func finishAll() {
        timer?.invalidate()
        timer = nil
        state = .finished

        let callback = onFinished
        onFinished = nil
        onPhaseChange = nil
        callback?()
    }
}
