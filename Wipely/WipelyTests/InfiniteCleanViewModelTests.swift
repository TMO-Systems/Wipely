//
//  InfiniteCleanViewModelTests.swift
//  WipelyTests
//
//  Tests für den Unendlichkeits-Modus: start/stop/reset,
//  Elapsed-Display-Formatierung.
//

import Testing
import Foundation
@testable import Wipely


@Suite("InfiniteCleanViewModel")
@MainActor
struct InfiniteCleanViewModelTests {

    @Test("Initial .idle, elapsed 0")
    func initialState() {
        let vm = InfiniteCleanViewModel()
        #expect(vm.state == .idle)
        #expect(vm.elapsed == 0)
        #expect(vm.startedAt == nil)
    }

    @Test("start() setzt state .running + startedAt")
    func startSetsRunning() {
        let vm = InfiniteCleanViewModel()
        vm.start()
        defer { vm.stop() }

        #expect(vm.state == .running)
        #expect(vm.startedAt != nil)
    }

    @Test("stop() während running setzt state auf .finished")
    func stopFinishes() {
        let vm = InfiniteCleanViewModel()
        vm.start()
        vm.stop()

        #expect(vm.state == .finished)
    }

    @Test("reset() bringt zurück zu .idle + elapsed 0")
    func resetReturnsToIdle() {
        let vm = InfiniteCleanViewModel()
        vm.start()
        vm.stop()
        vm.reset()

        #expect(vm.state == .idle)
        #expect(vm.elapsed == 0)
        #expect(vm.startedAt == nil)
    }

    @Test("elapsedDisplay formatiert unter 1h als M:SS")
    func displayFormatShort() {
        let vm = InfiniteCleanViewModel()
        vm.start()
        vm.stop()
        // Direkt den internen State setzen geht nicht (private set), also
        // prüfen wir die Default-Ausgabe kurz nach Start — Format muss
        // passen auch bei 0.
        #expect(vm.elapsedDisplay == "0:00")
    }

    @Test("Zweites start() während running wird ignoriert")
    func doubleStartIgnored() {
        let vm = InfiniteCleanViewModel()
        vm.start()
        defer { vm.stop() }

        let firstStart = vm.startedAt
        vm.start()  // sollte ignoriert werden
        #expect(vm.startedAt == firstStart)
    }
}
