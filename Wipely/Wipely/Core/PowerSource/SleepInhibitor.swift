//
//  SleepInhibitor.swift
//  Wipely › Core › PowerSource
//
//  Verhindert System- und Display-Sleep während einer aktiven Reinigung.
//  Ohne das würde macOS nach ein paar Minuten Idle-Zeit den Bildschirm
//  ausschalten — unser Countdown wäre unsichtbar, der User verwirrt.
//
//  IOKit's Power-Management-Assertions sind die offizielle API dafür.
//  Sandboxing-kompatibel, App-Store-safe, kein Root nötig.
//
//  Zwei Assertion-Typen werden kombiniert:
//    - kIOPMAssertionTypeNoDisplaySleep: Display bleibt an
//    - kIOPMAssertionTypePreventUserIdleSystemSleep: System geht nicht
//      in Idle-Sleep (auch wenn Display theoretisch aus wäre)
//
//  Die Assertion wird beim `start()` angelegt und beim `stop()` released.
//  Wenn die App crasht oder terminiert, räumt der Kernel automatisch auf.
//

import Foundation
import IOKit.pwr_mgt
import os


// MARK: - Protokoll

/// Abstrahiert das Verhindern von System-Sleep. Protocol-basiert für
/// Testbarkeit — Tests müssen keine echten Kernel-Assertions anlegen.
protocol SleepInhibiting {

    /// Erzeugt eine Power-Assertion, die Display- und Idle-System-Sleep
    /// verhindert. Idempotent: mehrfacher Aufruf ist ein No-Op.
    func start(reason: String)

    /// Released alle aktiven Assertions.
    func stop()

    /// Ob aktuell eine Assertion aktiv ist.
    var isActive: Bool { get }
}


// MARK: - Produktions-Implementierung

@MainActor
final class SystemSleepInhibitor: SleepInhibiting {

    private var displaySleepAssertion: IOPMAssertionID = IOPMAssertionID(0)
    private var idleSystemSleepAssertion: IOPMAssertionID = IOPMAssertionID(0)

    private(set) var isActive: Bool = false


    func start(reason: String) {
        guard !isActive else { return }

        let reasonCF = reason as CFString

        // Assertion 1: Display bleibt an
        let displayResult = IOPMAssertionCreateWithName(
            kIOPMAssertionTypeNoDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reasonCF,
            &displaySleepAssertion
        )

        // Assertion 2: System geht nicht in Idle-Sleep
        let systemResult = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reasonCF,
            &idleSystemSleepAssertion
        )

        if displayResult == kIOReturnSuccess && systemResult == kIOReturnSuccess {
            isActive = true
            WipelyLogger.power.info(
                "SleepInhibitor aktiv (Grund: \(reason, privacy: .public))"
            )
        } else {
            WipelyLogger.power.error(
                "SleepInhibitor konnte nicht aktiviert werden (Display: \(displayResult, privacy: .public), System: \(systemResult, privacy: .public))"
            )
            // Cleanup von teil-angelegten Assertions
            _ = IOPMAssertionRelease(displaySleepAssertion)
            _ = IOPMAssertionRelease(idleSystemSleepAssertion)
            displaySleepAssertion = IOPMAssertionID(0)
            idleSystemSleepAssertion = IOPMAssertionID(0)
        }
    }


    func stop() {
        guard isActive else { return }

        _ = IOPMAssertionRelease(displaySleepAssertion)
        _ = IOPMAssertionRelease(idleSystemSleepAssertion)

        displaySleepAssertion = IOPMAssertionID(0)
        idleSystemSleepAssertion = IOPMAssertionID(0)
        isActive = false

        WipelyLogger.power.info("SleepInhibitor released")
    }
}
