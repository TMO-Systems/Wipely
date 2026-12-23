//
//  FullCleanViewModelTests.swift
//  WipelyTests
//
//  Tests für Phase-Enum und FullCleanViewModel's State-Machine.
//  Wie bei QuickClean: nur zeit-unabhängige Tests, Timer-Details werden
//  manuell via M2.7-Checkliste verifiziert.
//

import Testing
import Foundation
@testable import Wipely


@Suite("Phase — Enum")
struct PhaseEnumTests {

    @Test("Drei Phasen in fester Reihenfolge")
    func threePhases() {
        #expect(Phase.allCases.count == 3)
        #expect(Phase.allCases == [.tastatur, .trackpad, .display])
    }

    @Test("Alle Phasen haben nicht-leere Display-Namen + Tipps")
    func nonEmptyDisplayInfos() {
        for phase in Phase.allCases {
            #expect(!phase.displayName.isEmpty)
            #expect(!phase.cleaningTip.isEmpty)
        }
    }

    @Test("Dauern: 60 / 45 / 75")
    func phaseDurations() {
        #expect(Phase.tastatur.duration == 60)
        #expect(Phase.trackpad.duration == 45)
        #expect(Phase.display.duration == 75)
    }

    @Test("Gesamt-Dauer ist 180 Sekunden (3 Minuten)")
    func totalDuration() {
        #expect(Phase.totalDuration == 180)
    }

    @Test("next() verkettet tastatur → trackpad → display → nil")
    func nextChain() {
        #expect(Phase.tastatur.next == .trackpad)
        #expect(Phase.trackpad.next == .display)
        #expect(Phase.display.next == nil)
    }

    @Test("isDisplayPhase ist true genau für .display")
    func isDisplayPhaseFlag() {
        #expect(!Phase.tastatur.isDisplayPhase)
        #expect(!Phase.trackpad.isDisplayPhase)
        #expect(Phase.display.isDisplayPhase)
    }
}


@Suite("FullCleanViewModel — State-Machine")
@MainActor
struct FullCleanViewModelStateTests {

    @Test("Initialer State ist .idle, Phase 1 als Default")
    func initialState() {
        let viewModel = FullCleanViewModel()
        #expect(viewModel.state == .idle)
        #expect(viewModel.currentPhase == .tastatur)
        #expect(viewModel.phaseRemaining == 0)
    }

    @Test("start() wechselt zu .running, Phase 1, Tastatur-Dauer")
    func startSetsRunning() {
        let viewModel = FullCleanViewModel()
        defer { viewModel.stop() }

        viewModel.startWithDefaultPhases(
            onPhaseChange: { _ in },
            onFinished: {}
        )

        #expect(viewModel.state == .running)
        #expect(viewModel.currentPhase == .tastatur)
        #expect(viewModel.currentPhaseIndex == 0)
        #expect(viewModel.totalPhaseCount == 3)
        #expect(viewModel.phaseRemaining == 60)
        #expect(viewModel.currentPhaseDuration == 60)
        #expect(viewModel.startedAt != nil)
    }

    @Test("startWithDefaultPhases mit Override-Durations nutzt die Override-Werte")
    func startWithOverride() {
        let viewModel = FullCleanViewModel()
        defer { viewModel.stop() }

        viewModel.startWithDefaultPhases(
            phaseDurationProvider: { _ in 2 },
            onPhaseChange: { _ in },
            onFinished: {}
        )

        #expect(viewModel.phaseRemaining == 2)
    }

    @Test("start() mit expliziter plan-Liste folgt der Reihenfolge")
    func startWithExplicitPlans() {
        let viewModel = FullCleanViewModel()
        defer { viewModel.stop() }

        let plans = [
            PhasePlan(kind: .display,  duration: 20),
            PhasePlan(kind: .tastatur, duration: 10),
        ]
        viewModel.start(plans: plans, onPhaseChange: { _ in }, onFinished: {})

        #expect(viewModel.currentPhase == .display)
        #expect(viewModel.phaseRemaining == 20)
        #expect(viewModel.totalPhaseCount == 2)
    }

    @Test("start() mit leeren plans wird ignoriert")
    func startWithEmptyPlansIgnored() {
        let viewModel = FullCleanViewModel()
        viewModel.start(plans: [], onPhaseChange: { _ in }, onFinished: {})
        #expect(viewModel.state == .idle)
    }

    @Test("stop() während running setzt state auf .finished")
    func stopFinishes() {
        let viewModel = FullCleanViewModel()
        viewModel.startWithDefaultPhases(onPhaseChange: { _ in }, onFinished: {})
        viewModel.stop()

        #expect(viewModel.state == .finished)
    }

    @Test("reset() bringt zurück zu idle + Phase 1")
    func resetReturnsToIdle() {
        let viewModel = FullCleanViewModel()
        viewModel.startWithDefaultPhases(onPhaseChange: { _ in }, onFinished: {})
        viewModel.stop()

        viewModel.reset()
        #expect(viewModel.state == .idle)
        #expect(viewModel.currentPhase == .tastatur)
        #expect(viewModel.startedAt == nil)
    }

    @Test("Zweites start() während running wird ignoriert")
    func startWhileRunningIgnored() {
        let viewModel = FullCleanViewModel()
        defer { viewModel.stop() }

        viewModel.startWithDefaultPhases(onPhaseChange: { _ in }, onFinished: {})
        let firstStartedAt = viewModel.startedAt

        viewModel.startWithDefaultPhases(onPhaseChange: { _ in }, onFinished: {})
        #expect(viewModel.startedAt == firstStartedAt)
    }
}
