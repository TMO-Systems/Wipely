//
//  InputBlockerTests.swift
//  WipelyTests
//
//  Tests für InputBlocker. Schwerpunkt: was OHNE echten CGEventTap testbar
//  ist — initial State, Error-Typen, Event-Mask-Struktur.
//
//  Der echte Scharfschalt-Test mit CGEventTap lässt sich nicht als Unit-Test
//  automatisieren: er braucht eine granted Accessibility-Permission, macht
//  System-Calls und könnte die Tastatur für einen Testlauf blockieren.
//  Stattdessen verifiziert der manuelle Test-Checkliste in M1.8.
//

import Testing
@testable import Wipely


@Suite("InputBlockerError")
struct InputBlockerErrorTests {

    @Test("Alle Error-Cases sind unterscheidbar und Equatable")
    func errorEquatable() {
        #expect(InputBlockerError.noAccessibilityPermission
                == InputBlockerError.noAccessibilityPermission)

        #expect(InputBlockerError.tapCreationFailed
                != InputBlockerError.noAccessibilityPermission)

        #expect(InputBlockerError.runLoopSourceCreationFailed
                != InputBlockerError.tapCreationFailed)
    }
}


@Suite("SystemInputBlocker — Initial State")
@MainActor
struct SystemInputBlockerInitialStateTests {

    @Test("Frische Instanz ist nicht aktiv")
    func freshInstanceIsInactive() {
        let blocker = SystemInputBlocker()
        #expect(blocker.isActive == false)
    }

    @Test("stop() auf inaktivem Blocker ist No-Op (kein Crash)")
    func stopOnInactiveIsNoOp() {
        let blocker = SystemInputBlocker()
        blocker.stop()
        #expect(blocker.isActive == false)
    }
}


// MARK: - Mock für Tests höherer Schichten

/// Test-Double für InputBlocking. Kein Integration mit macOS — nur State-
/// Tracking für Behaviour-Tests (z.B. MainWindowViewModel-Tests).
@MainActor
final class MockInputBlocker: InputBlocking {

    private(set) var isActive: Bool = false
    private(set) var startCalls: Int = 0
    private(set) var stopCalls: Int = 0

    /// Wenn != nil, wirft `start()` diesen Fehler. Für Error-Path-Tests.
    var errorToThrowOnStart: InputBlockerError?

    func start() throws {
        startCalls += 1
        if let error = errorToThrowOnStart {
            throw error
        }
        isActive = true
    }

    func stop() {
        stopCalls += 1
        isActive = false
    }
}


// MARK: - F-23 (Audit Tranche 5): Crash-Recovery-Sicherheitsnetze

/// Tests, die das Sicherheits-Verhalten bei abrupten Abbrüchen
/// dokumentieren. Echte SIGKILL/SIGSEGV-Simulation ist mit Unit-Tests
/// nicht möglich (würde den Test-Runner mit-killen). Stattdessen testen
/// wir die *Eigenschaften*, die Sicherheit garantieren:
///
/// 1. **Mehrfaches `stop()` ist idempotent** — wenn ein Crash-Handler
///    `stop()` aufruft und der reguläre Lifecycle ebenfalls, darf das
///    nicht doppelt-aufräumen oder crashen.
///
/// 2. **`stop()` ohne `start()` ist No-Op** — der reine Crash, bei dem
///    der Kernel CGEventTap automatisch aufräumt, hinterlässt im
///    nächsten App-Start einen frischen Blocker, der ohne vorherigen
///    `start()` korrekt `stop()`-bar sein muss.
///
/// 3. **`isActive`-Flag bleibt konsistent** — kein false-positive,
///    nachdem `stop()` lief.
///
/// Das eigentliche Kernel-Cleanup ist nicht testbar (Apple-API,
/// hardware-abhängig), aber dokumentiert in `docs/EMERGENCY-EXIT.md`
/// + Apple's CGEventTapCreate-Doc. Die Sicherheitsdoku verweist
/// darauf.
@Suite("SystemInputBlocker — Crash-Recovery-Eigenschaften (F-23)")
@MainActor
struct SystemInputBlockerCrashRecoveryTests {

    @Test("Doppeltes stop() crasht nicht und bleibt inaktiv")
    func doubleStopIsIdempotent() {
        let blocker = SystemInputBlocker()
        blocker.stop()
        blocker.stop()
        blocker.stop()
        #expect(blocker.isActive == false)
    }

    @Test("Frischer Blocker nach simuliertem Crash (kein start) ist stop-bar")
    func freshBlockerAfterCrashIsStopSafe() {
        // Szenario: vorheriger Prozess ist gecrasht → Kernel hat
        // CGEventTap aufgeräumt → neuer Prozess startet → seine
        // SystemInputBlocker-Instanz ist frisch, hatte nie start().
        // Falls die App jetzt aus irgendeinem Grund stop() ruft
        // (z.B. cleanup() in einer deinit), darf das nicht crashen.
        let freshBlocker = SystemInputBlocker()
        #expect(freshBlocker.isActive == false)
        freshBlocker.stop()
        freshBlocker.stop()
        #expect(freshBlocker.isActive == false)
    }
}


/// Crash-Recovery-Tests auf der Mock-Ebene: höhere App-Layer (z.B.
/// MainWindowViewModel) müssen mit einem Blocker, der mitten in einer
/// Session „weggekickt" wurde, sauber umgehen können.
@Suite("MockInputBlocker — Crash-Recovery")
@MainActor
struct MockInputBlockerCrashRecoveryTests {

    @Test("Mock kann nach simuliertem unerwarteten Stop neu starten")
    func mockSurvivesUnexpectedStop() throws {
        let mock = MockInputBlocker()
        try mock.start()
        #expect(mock.isActive == true)

        // Simuliert: externer Stop (Signal-Handler, Crash-Cleanup)
        mock.stop()
        #expect(mock.isActive == false)

        // Reguläre Start-Logik muss danach wieder klappen
        try mock.start()
        #expect(mock.isActive == true)
        #expect(mock.startCalls == 2)
        #expect(mock.stopCalls == 1)
    }

    @Test("Mock toleriert mehrere Stops in Folge")
    func mockToleratesMultipleStops() throws {
        let mock = MockInputBlocker()
        try mock.start()
        mock.stop()
        mock.stop()
        mock.stop()
        #expect(mock.isActive == false)
        #expect(mock.stopCalls == 3)
    }
}


@Suite("MockInputBlocker — Self-Test")
@MainActor
struct MockInputBlockerTests {

    @Test("Mock startet und trackt isActive korrekt")
    func mockStartsAndTracksState() throws {
        let mock = MockInputBlocker()
        #expect(mock.isActive == false)
        try mock.start()
        #expect(mock.isActive == true)
        mock.stop()
        #expect(mock.isActive == false)
    }

    @Test("Mock zählt Start/Stop-Aufrufe")
    func mockCountsCalls() throws {
        let mock = MockInputBlocker()
        try mock.start()
        try mock.start()
        mock.stop()

        #expect(mock.startCalls == 2)
        #expect(mock.stopCalls == 1)
    }

    @Test("Mock wirft konfigurierten Fehler bei start()")
    func mockThrowsConfiguredError() {
        let mock = MockInputBlocker()
        mock.errorToThrowOnStart = .noAccessibilityPermission

        #expect(throws: InputBlockerError.noAccessibilityPermission) {
            try mock.start()
        }
    }
}
