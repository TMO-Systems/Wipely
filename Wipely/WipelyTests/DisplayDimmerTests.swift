//
//  DisplayDimmerTests.swift
//  WipelyTests
//
//  Unit-Tests für den DisplayDimmer. Der echte `SystemDisplayDimmer`
//  kann in einem Headless-Unit-Test-Setup das Display nicht wirklich
//  dimmen, aber wir testen hier das Protokoll-Verhalten des
//  `NoopDisplayDimmer` + ein aufzeichnender Mock, den die
//  MainWindowViewModel-Tests in M3.8 weiterverwenden können.
//

import Testing
@testable import Wipely


@Suite("DisplayDimmer — Mock + Noop")
@MainActor
struct DisplayDimmerTests {

    @Test("NoopDisplayDimmer akzeptiert Aufrufe ohne Effekt")
    func noopDoesNothing() {
        let dimmer = NoopDisplayDimmer()
        dimmer.dim(to: 0.1)
        dimmer.dim(to: 0.5)
        dimmer.restore()
        // Kein Assert nötig — Test verifiziert nur, dass keine Crashes
        // oder ungewollten Side-Effects auftreten. Expectation-free ok.
    }

    @Test("MockDimmer zeichnet dim/restore-Aufrufe auf")
    func mockRecordsCalls() {
        let mock = MockDisplayDimmer()

        mock.dim(to: 0.12)
        mock.dim(to: 0.3)
        mock.restore()

        #expect(mock.dimCalls == [0.12, 0.3])
        #expect(mock.restoreCount == 1)
    }

    @Test("MockDimmer kann für späteren Test-Import genutzt werden")
    func mockShape() {
        let mock = MockDisplayDimmer()
        #expect(mock.dimCalls.isEmpty)
        #expect(mock.restoreCount == 0)
    }
}


// MARK: - Mock

@MainActor
final class MockDisplayDimmer: DisplayDimming {
    private(set) var dimCalls: [Double] = []
    private(set) var restoreCount: Int = 0

    func dim(to factor: Double) {
        dimCalls.append(factor)
    }

    func restore() {
        restoreCount += 1
    }
}
