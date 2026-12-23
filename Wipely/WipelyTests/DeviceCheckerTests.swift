//
//  DeviceCheckerTests.swift
//  WipelyTests
//
//  Unit-Tests für DeviceChecker.isMacBook() — überprüft die Parser-Logik
//  ohne echten sysctl- oder IOKit-Call (via Mock-Protokolle).
//
//  Swift Testing Framework (seit Xcode 16, moderne Alternative zu XCTest):
//    - `import Testing` statt `import XCTest`
//    - `@Test("Beschreibung")` statt `func testXyz()`-Präfix
//    - `#expect(bedingung)` statt `XCTAssertEqual(a, b)`
//    - `@Suite("Gruppenname")` für Ordnung in der Xcode-Test-Navigator-Ansicht
//  Vorteile: Tests sind in Klartext formuliert wie eine Spezifikation —
//  Man kann die Namen in Xcode's Sidebar lesen und versteht auch ohne
//  Code-Wissen, was jeder Test prüft.
//

import Testing

// `@testable import` erlaubt den Zugriff auf `internal`-Symbole (Standard-
// Sichtbarkeit in Swift). Ohne `@testable` müssten DeviceChecker & Protokolle
// als `public` markiert sein — das wäre API-Aufblähung, nur für Tests.
@testable import Wipely


// MARK: - Test-Doubles (Mocks)

/// Mock für DeviceModelReading: liefert einen fest konfigurierten Modell-String.
/// Swift-Konzept: `struct` mit einer stored property und einer Methode — das
/// reicht, um jedes Protocol mit genau einem Member zu erfüllen.
private struct StubModelReader: DeviceModelReading {
    let model: String
    func readModelIdentifier() -> String { model }
}

/// Mock für PowerSourceQuerying: liefert konfigurierbares Bool.
private struct StubPowerQuery: PowerSourceQuerying {
    let hasBattery: Bool
    func hasInternalBattery() -> Bool { hasBattery }
}


// MARK: - Tests

@Suite("DeviceChecker — MacBook-Detektion")
struct DeviceCheckerTests {

    // MARK: Klassisches Naming (bis M1)

    @Test("Klassischer MacBook-Air-Identifier wird als MacBook erkannt")
    func classicMacBookAirIsAccepted() {
        let result = DeviceChecker.isMacBook(
            modelReader: StubModelReader(model: "MacBookAir10,1"),
            powerQuery: StubPowerQuery(hasBattery: true),
            environment: [:]
        )
        #expect(result == true)
    }

    @Test("Klassischer MacBook-Pro-Identifier wird als MacBook erkannt")
    func classicMacBookProIsAccepted() {
        let result = DeviceChecker.isMacBook(
            modelReader: StubModelReader(model: "MacBookPro18,3"),
            powerQuery: StubPowerQuery(hasBattery: true),
            environment: [:]
        )
        #expect(result == true)
    }

    // MARK: Apple-Silicon-Naming (M2+)

    @Test("Apple-Silicon-MacBook (Mac16,12 + Battery) wird als MacBook erkannt")
    func appleSiliconMacBookWithBatteryIsAccepted() {
        let result = DeviceChecker.isMacBook(
            modelReader: StubModelReader(model: "Mac16,12"),
            powerQuery: StubPowerQuery(hasBattery: true),
            environment: [:]
        )
        #expect(result == true)
    }

    @Test("Apple-Silicon-Gerät OHNE Battery (generischer Mac mini) wird abgelehnt")
    func appleSiliconWithoutBatteryIsRejected() {
        let result = DeviceChecker.isMacBook(
            modelReader: StubModelReader(model: "Mac14,3"),
            powerQuery: StubPowerQuery(hasBattery: false),
            environment: [:]
        )
        #expect(result == false)
    }

    // MARK: Klar erkennbare Desktop-Macs

    @Test("Mac mini mit klassischem Naming wird abgelehnt")
    func classicMacMiniIsRejected() {
        let result = DeviceChecker.isMacBook(
            modelReader: StubModelReader(model: "Macmini9,1"),
            powerQuery: StubPowerQuery(hasBattery: false),
            environment: [:]
        )
        #expect(result == false)
    }

    @Test("iMac wird abgelehnt")
    func iMacIsRejected() {
        let result = DeviceChecker.isMacBook(
            modelReader: StubModelReader(model: "iMac21,1"),
            powerQuery: StubPowerQuery(hasBattery: false),
            environment: [:]
        )
        #expect(result == false)
    }

    @Test("Mac Studio wird abgelehnt")
    func macStudioIsRejected() {
        let result = DeviceChecker.isMacBook(
            modelReader: StubModelReader(model: "MacStudio1,1"),
            powerQuery: StubPowerQuery(hasBattery: false),
            environment: [:]
        )
        #expect(result == false)
    }

    @Test("Leerer Modell-String wird abgelehnt (konservativer Fallback)")
    func emptyModelStringIsRejected() {
        let result = DeviceChecker.isMacBook(
            modelReader: StubModelReader(model: ""),
            powerQuery: StubPowerQuery(hasBattery: false),
            environment: [:]
        )
        #expect(result == false)
    }

    // MARK: Environment-Override (Test-Hook)

    @Test("Env-Variable WIPELY_SIMULATE_DEVICE=macbook erzwingt true, auch wenn hw.model anderes sagt")
    func envVarMacBookOverridesToTrue() {
        let result = DeviceChecker.isMacBook(
            modelReader: StubModelReader(model: "Macmini9,1"),  // wäre eigentlich false
            powerQuery: StubPowerQuery(hasBattery: false),
            environment: ["WIPELY_SIMULATE_DEVICE": "macbook"]
        )
        #expect(result == true)
    }

    @Test("Env-Variable WIPELY_SIMULATE_DEVICE=macmini erzwingt false, auch auf echtem MacBook")
    func envVarMacMiniOverridesToFalse() {
        let result = DeviceChecker.isMacBook(
            modelReader: StubModelReader(model: "MacBookAir10,1"),  // wäre eigentlich true
            powerQuery: StubPowerQuery(hasBattery: true),
            environment: ["WIPELY_SIMULATE_DEVICE": "macmini"]
        )
        #expect(result == false)
    }

    @Test("Env-Variable case-insensitive — 'MacBook' gross geschrieben greift auch")
    func envVarIsCaseInsensitive() {
        let result = DeviceChecker.isMacBook(
            modelReader: StubModelReader(model: "iMac21,1"),
            powerQuery: StubPowerQuery(hasBattery: false),
            environment: ["WIPELY_SIMULATE_DEVICE": "MACBOOK"]
        )
        #expect(result == true)
    }
}
