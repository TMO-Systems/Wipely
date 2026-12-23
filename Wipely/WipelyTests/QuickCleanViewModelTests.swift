//
//  QuickCleanViewModelTests.swift
//  WipelyTests
//
//  Unit-Tests für QuickCleanViewModel. Bewusst beschränkt auf
//  zeit-unabhängige State-Machine-Prüfungen — Timer-Verhalten
//  (Tick-Rate, onFinished-Timing, Progress-Berechnung) wird in M1.8
//  manuell am Gerät verifiziert, weil zeit-basierte Unit-Tests mit
//  Swift Testing's asynchronem Runner in der aktuellen Toolchain zu
//  Flakiness/Crashes führen.
//

import Testing
import Foundation
@testable import Wipely


@Suite("QuickCleanViewModel — State-Machine")
@MainActor
struct QuickCleanViewModelStateTests {

    @Test("Initialer State ist .idle")
    func initialStateIsIdle() {
        let viewModel = QuickCleanViewModel()
        #expect(viewModel.state == .idle)
        #expect(viewModel.remaining == 0)
        #expect(viewModel.remainingSeconds == 0)
    }

    @Test("start() setzt state auf running und remaining auf duration")
    func startSetsStateAndRemaining() {
        let viewModel = QuickCleanViewModel()
        viewModel.start(duration: 60, onFinished: {})
        defer { viewModel.stop() }

        #expect(viewModel.state == .running)
        #expect(viewModel.remaining == 60)
        #expect(viewModel.totalDuration == 60)
        #expect(viewModel.remainingSeconds == 60)
    }

    @Test("stop() während running setzt state auf .finished")
    func stopWhileRunningFinishes() {
        let viewModel = QuickCleanViewModel()
        viewModel.start(duration: 60, onFinished: {})
        viewModel.stop()

        #expect(viewModel.state == .finished)
    }

    @Test("reset() auf finished bringt zurück zu idle")
    func resetReturnsToIdle() {
        let viewModel = QuickCleanViewModel()
        viewModel.start(duration: 60, onFinished: {})
        viewModel.stop()

        viewModel.reset()
        #expect(viewModel.state == .idle)
        #expect(viewModel.remaining == 0)
        #expect(viewModel.totalDuration == 0)
    }

    @Test("Zweites start() während running wird ignoriert")
    func startWhileRunningIsIgnored() {
        let viewModel = QuickCleanViewModel()
        viewModel.start(duration: 60, onFinished: {})
        defer { viewModel.stop() }

        viewModel.start(duration: 30, onFinished: {})
        #expect(viewModel.totalDuration == 60)
    }

    @Test("Initialer remainingSeconds und progress bei duration=0")
    func zeroDurationState() {
        let viewModel = QuickCleanViewModel()
        // Ohne start(): defaults sollten robust sein
        #expect(viewModel.progress == 0)
        #expect(viewModel.remainingSeconds == 0)
    }
}
