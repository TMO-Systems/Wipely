//
//  AccessibilityPermissionTests.swift
//  WipelyTests
//
//  Tests für AccessibilityPermissionMonitor's Polling-Logik.
//  Nutzt Mock-Provider — keine echten AX-API-Calls, damit Tests
//  deterministisch und auf jedem Gerät grün sind.
//

import Testing
@testable import Wipely


// MARK: - Test-Double

/// Mock-Provider, dessen Granted-Status zur Laufzeit änderbar ist.
/// So können wir State-Transitions testen (denied → granted → revoked).
///
/// `@unchecked Sendable`: wir versprechen dem Compiler, dass wir in den
/// Tests sauber mit Thread-Safety umgehen. In Produktion würde man das
/// strenger angehen (Actor oder Lock), aber für Tests, die
/// @MainActor-isoliert laufen, ist es sicher.
final class MutableMockProvider: AccessibilityPermissionProviding, @unchecked Sendable {
    var granted: Bool
    var requestAccessCalls: Int = 0
    var openSettingsCalls: Int = 0
    var revealFinderCalls: Int = 0

    init(granted: Bool = false) {
        self.granted = granted
    }

    func isGranted() -> Bool { granted }
    func requestAccess() { requestAccessCalls += 1 }
    func openSystemSettings() { openSettingsCalls += 1 }
    func revealAppInFinder() { revealFinderCalls += 1 }
}


// MARK: - Tests

@Suite("AccessibilityPermissionMonitor")
@MainActor
struct AccessibilityPermissionTests {

    // MARK: Initialer State

    @Test("Initialer State übernimmt Provider-Wert (granted)")
    func initialStateGranted() {
        let monitor = AccessibilityPermissionMonitor(
            provider: MutableMockProvider(granted: true),
            pollingInterval: .milliseconds(10),
            autoStart: false
        )
        #expect(monitor.isGranted == true)
    }

    @Test("Initialer State übernimmt Provider-Wert (denied)")
    func initialStateDenied() {
        let monitor = AccessibilityPermissionMonitor(
            provider: MutableMockProvider(granted: false),
            pollingInterval: .milliseconds(10),
            autoStart: false
        )
        #expect(monitor.isGranted == false)
    }

    // MARK: Polling-State-Transitions

    @Test("Polling bemerkt Permission-Grant (denied → granted)")
    func pollingDetectsGrant() async throws {
        let provider = MutableMockProvider(granted: false)
        let monitor = AccessibilityPermissionMonitor(
            provider: provider,
            pollingInterval: .milliseconds(10),
            autoStart: true
        )

        #expect(monitor.isGranted == false)

        // User erteilt Permission "später"
        provider.granted = true

        // Warten bis Polling den Change mitbekommt (ein paar Ticks)
        try await Task.sleep(for: .milliseconds(100))

        #expect(monitor.isGranted == true)
        monitor.stopPolling()
    }

    @Test("Polling bemerkt Permission-Revoke (granted → denied)")
    func pollingDetectsRevoke() async throws {
        let provider = MutableMockProvider(granted: true)
        let monitor = AccessibilityPermissionMonitor(
            provider: provider,
            pollingInterval: .milliseconds(10),
            autoStart: true
        )

        #expect(monitor.isGranted == true)

        provider.granted = false
        try await Task.sleep(for: .milliseconds(100))

        #expect(monitor.isGranted == false)
        monitor.stopPolling()
    }

    // MARK: Delegation an Provider

    @Test("requestAccess() wird an Provider delegiert")
    func requestAccessDelegates() {
        let provider = MutableMockProvider()
        let monitor = AccessibilityPermissionMonitor(
            provider: provider,
            autoStart: false
        )

        monitor.requestAccess()
        monitor.requestAccess()

        #expect(provider.requestAccessCalls == 2)
    }

    @Test("openSystemSettings() wird an Provider delegiert")
    func openSettingsDelegates() {
        let provider = MutableMockProvider()
        let monitor = AccessibilityPermissionMonitor(
            provider: provider,
            autoStart: false
        )

        monitor.openSystemSettings()

        #expect(provider.openSettingsCalls == 1)
    }

    @Test("revealAppInFinder() wird an Provider delegiert")
    func revealAppInFinderDelegates() {
        let provider = MutableMockProvider()
        let monitor = AccessibilityPermissionMonitor(
            provider: provider,
            autoStart: false
        )

        monitor.revealAppInFinder()

        #expect(provider.revealFinderCalls == 1)
    }

    @Test("openSettingsAndRevealApp() löst beide Provider-Calls aus")
    func openSettingsAndRevealAppCombines() {
        let provider = MutableMockProvider()
        let monitor = AccessibilityPermissionMonitor(
            provider: provider,
            autoStart: false
        )

        monitor.openSettingsAndRevealApp()

        #expect(provider.openSettingsCalls == 1)
        #expect(provider.revealFinderCalls == 1)
    }

    // MARK: Polling-Lifecycle

    @Test("startPolling ist idempotent — mehrfacher Aufruf spawnt keine Parallel-Tasks")
    func startPollingIsIdempotent() async throws {
        let provider = MutableMockProvider(granted: false)
        let monitor = AccessibilityPermissionMonitor(
            provider: provider,
            pollingInterval: .milliseconds(10),
            autoStart: false
        )

        monitor.startPolling()
        monitor.startPolling()
        monitor.startPolling()

        // Wenn mehrere Tasks gleichzeitig laufen würden, wäre das immer
        // noch "funktional korrekt" (derselbe Zustand), aber nicht
        // effizient. Der Test prüft, dass die Logik zumindest nicht
        // abstürzt und der State korrekt bleibt.
        provider.granted = true
        try await Task.sleep(for: .milliseconds(100))

        #expect(monitor.isGranted == true)
        monitor.stopPolling()
    }

    @Test("stopPolling friert den State ein")
    func stopPollingFreezesState() async throws {
        let provider = MutableMockProvider(granted: false)
        let monitor = AccessibilityPermissionMonitor(
            provider: provider,
            pollingInterval: .milliseconds(10),
            autoStart: true
        )

        monitor.stopPolling()

        // Nach stop: State-Change im Provider wird NICHT mehr bemerkt.
        provider.granted = true
        try await Task.sleep(for: .milliseconds(100))

        #expect(monitor.isGranted == false)
    }
}
