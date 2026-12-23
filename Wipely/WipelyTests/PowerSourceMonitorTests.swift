//
//  PowerSourceMonitorTests.swift
//  WipelyTests
//
//  Tests für PowerSourceMonitor. Der echte SystemPowerSourceMonitor
//  lässt sich im Unit-Test nicht ansteuern (braucht physisches Kabel-
//  Ziehen am Mac) — daher beschränken wir uns auf das Protocol-Contract
//  + ein Test-Double, das ViewModel-Integration testbar macht.
//

import Testing
@testable import Wipely


@Suite("MockPowerSourceMonitor — Self-Test")
@MainActor
struct MockPowerSourceMonitorTests {

    @Test("Initialer State ist nicht aktiv")
    func initiallyInactive() {
        let mock = MockPowerSourceMonitor()
        #expect(mock.isMonitoring == false)
    }

    @Test("startMonitoring aktiviert den Monitor")
    func startActivates() {
        let mock = MockPowerSourceMonitor()
        mock.startMonitoring(onCycle: {})
        #expect(mock.isMonitoring == true)
    }

    @Test("stopMonitoring deaktiviert den Monitor")
    func stopDeactivates() {
        let mock = MockPowerSourceMonitor()
        mock.startMonitoring(onCycle: {})
        mock.stopMonitoring()
        #expect(mock.isMonitoring == false)
    }

    @Test("simulateCycle() ruft den Callback auf, wenn aktiv")
    func simulateCycleFiresCallback() {
        let mock = MockPowerSourceMonitor()
        var cycleCount = 0
        mock.startMonitoring(onCycle: { cycleCount += 1 })

        mock.simulateCycle()
        mock.simulateCycle()

        #expect(cycleCount == 2)
    }

    @Test("simulateCycle() feuert nicht, wenn nicht aktiv")
    func simulateCycleIgnoredWhenInactive() {
        let mock = MockPowerSourceMonitor()
        var cycleCount = 0
        mock.startMonitoring(onCycle: { cycleCount += 1 })
        mock.stopMonitoring()

        mock.simulateCycle()

        #expect(cycleCount == 0)
    }
}


// MARK: - Mock

/// Test-Double für PowerSourceMonitoring. Anstelle von echten IOPS-Callbacks
/// bietet es `simulateCycle()`, das den Callback manuell triggert.
@MainActor
final class MockPowerSourceMonitor: PowerSourceMonitoring {

    private(set) var isMonitoring: Bool = false
    private var onCycle: (@MainActor () -> Void)?

    func startMonitoring(onCycle: @escaping @MainActor () -> Void) {
        self.onCycle = onCycle
        self.isMonitoring = true
    }

    func stopMonitoring() {
        self.onCycle = nil
        self.isMonitoring = false
    }

    /// Test-Helper: triggert den Callback manuell (wie ein echter Zyklus).
    func simulateCycle() {
        guard isMonitoring else { return }
        onCycle?()
    }
}
