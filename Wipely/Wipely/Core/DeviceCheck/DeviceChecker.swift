//
//  DeviceChecker.swift
//  Wipely › Core › DeviceCheck
//
//  Prüft, ob Wipely auf einem MacBook läuft. Desktop-Macs werden abgelehnt,
//  weil das Kern-Feature (interne Tastatur + Trackpad blockieren) auf
//  Geräten ohne eingebaute Tastatur sinnfrei ist.
//
//  DETEKTIONS-STRATEGIE (zwei Namens-Generationen abdecken):
//
//    1. Alte Macs (bis M1): hw.model = "MacBookAir10,1", "MacBookPro18,3"
//       → enthält den Substring "MacBook"
//
//    2. Neuere Apple Silicon (M2+): hw.model = "Mac16,12", "Mac14,7"
//       → generisches Schema `Mac<Zahl>,<Zahl>`, ohne "MacBook"-Prefix
//       → Fallback: Battery-Existenz via IOKit.ps — Desktop-Macs haben NIE
//         eine interne Batterie, MacBooks IMMER eine.
//
//  ARCHITEKTUR (Ports & Adapters / Hexagonal):
//
//  Zwei Protokolle trennen die Parser-Logik vom System-Call. In Produktion
//  werden die echten Implementierungen (SystemDeviceModelReader,
//  SystemPowerSourceQuery) genutzt; in Tests stattdessen Mocks.
//  Vorteil: Unit-Tests sind pure functions, keine Hardware-Abhängigkeit.
//
//  Analogie zu PHP: Protocol ist wie ein `interface`. Die Produktions-Klasse
//  (`SystemDeviceModelReader`) implementiert es mit echtem sysctl-Aufruf;
//  in PHPUnit-Tests würdest du einen Mock mit `$this->createMock(...)` bauen.
//  Swift macht das durch Default-Parameter-Values + einfaches Struct-Mock.
//
//  TEST-HOOK:
//
//  Environment-Variable `WIPELY_SIMULATE_DEVICE` überschreibt die Detektion.
//  Wird im Xcode-Scheme-Editor gesetzt (Run → Arguments → Env Variables).
//    WIPELY_SIMULATE_DEVICE=macbook  → erzwingt isMacBook() = true
//    WIPELY_SIMULATE_DEVICE=macmini  → erzwingt isMacBook() = false
//    (oder andere Werte: alles != "macbook" ergibt false)
//

import Foundation
import IOKit.ps


// MARK: - Abstrahierte Hardware-Quellen (Protokolle)

/// Liefert den hw.model-Identifier des laufenden Macs.
///
/// Swift-Konzept `protocol`: wie ein Interface in PHP oder Java.
/// Definiert das *was* (hier: eine Funktion, die einen String zurückgibt),
/// lässt das *wie* offen. Ermöglicht Austausch der Implementation ohne
/// Änderung am Aufrufer — zentrale Zutat für testbaren Code.
protocol DeviceModelReading {
    func readModelIdentifier() -> String
}

/// Prüft, ob das laufende System eine eingebaute Batterie hat.
protocol PowerSourceQuerying {
    func hasInternalBattery() -> Bool
}


// MARK: - Produktions-Implementierungen (echte System-Calls)

/// Reale sysctl-basierte Hardware-Abfrage.
struct SystemDeviceModelReader: DeviceModelReading {

    func readModelIdentifier() -> String {
        // sysctlbyname ist eine C-API aus dem BSD-Layer von macOS.
        // Swift's C-Interop funktioniert mit Pointern: wir müssen dem Aufruf
        // Variablen per `&`-Operator (wie in C) übergeben.
        //
        // Zweistufig:
        //   1. Erster Aufruf mit newp=nil: sysctl schreibt nur in `size`, wie viel
        //      Platz wir brauchen würden.
        //   2. Buffer allokieren, zweiter Aufruf: sysctl schreibt den String rein.
        //
        // `size_t` ist ein C-Typ für "irgendeine Größe im Speicher" — auf 64-Bit
        // Macs effektiv 8 Byte unsigned integer. Swift macht es als `Int` verfügbar.

        var size: size_t = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)

        // Sicherheitsnetz: Wenn sysctl 0 meldet (sollte nie passieren), brechen wir ab.
        guard size > 0 else { return "" }

        // `[CChar]` ist Swift's Array-Typ für C-Strings. Alle Elemente mit 0 vorbelegt.
        var buffer = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.model", &buffer, &size, nil, 0)

        // `String(cString:)` liest den C-String bis zum \0-Terminator und
        // liefert einen Swift-String zurück.
        return String(cString: buffer)
    }
}

/// Reale IOKit-basierte Batterie-Abfrage.
struct SystemPowerSourceQuery: PowerSourceQuerying {

    func hasInternalBattery() -> Bool {
        // IOKit.ps ist Apple's Power-Source-API. Sie liefert eine Liste aller
        // verfügbaren Strom-Quellen (AC, Battery, UPS …). Auf Desktop-Macs ist
        // diese Liste leer, auf MacBooks enthält sie mindestens "InternalBattery-0".
        //
        // Core-Foundation-Bridging: IOKit-APIs geben `Unmanaged<CFTypeRef>` zurück,
        // weil sie aus C stammen und Swift's ARC (Automatic Reference Counting)
        // nicht automatisch greift. `takeRetainedValue()` übergibt den Besitz
        // an Swift, sodass ARC das Objekt sauber freigibt.

        guard let infoRef = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else {
            // Wenn IOKit nichts liefert: konservativ als "keine Batterie" werten.
            return false
        }

        guard let sources = IOPSCopyPowerSourcesList(infoRef)?.takeRetainedValue()
                as? [CFTypeRef] else {
            return false
        }

        // Auf Desktop-Macs: sources.isEmpty == true.
        // Auf MacBooks: mindestens ein Eintrag.
        return !sources.isEmpty
    }
}


// MARK: - Die eigentliche Entscheidungs-Logik

/// Namespace-Enum — enthält nur die statische `isMacBook(...)`-Funktion.
enum DeviceChecker {

    /// Test-Hook: Xcode-Scheme-Editor → Run → Arguments → Env Variables.
    private static let simulateDeviceEnvKey = "WIPELY_SIMULATE_DEVICE"

    /// Entscheidet, ob das System ein MacBook ist.
    ///
    /// Default-Parameter erlauben zwei Aufruf-Varianten:
    /// - Produktion: `DeviceChecker.isMacBook()` — alle Defaults aktiv
    /// - Tests: `DeviceChecker.isMacBook(modelReader: StubReader(...))`
    ///
    /// - Parameters:
    ///   - modelReader: Quelle des hw.model-Strings. Default = echtes sysctl.
    ///   - powerQuery:  Quelle der Batterie-Info. Default = echtes IOKit.
    ///   - environment: Prozess-Umgebungsvariablen. Default = ProcessInfo.
    /// - Returns: `true`, wenn MacBook (echt oder per Env-Override).
    static func isMacBook(
        modelReader: DeviceModelReading = SystemDeviceModelReader(),
        powerQuery: PowerSourceQuerying = SystemPowerSourceQuery(),
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Bool {

        // 1) Env-Override hat höchste Priorität — vor jedem System-Call.
        //    Swift's `if let`-Binding entpackt den Optional-Rückgabewert von
        //    dictionary[key] sauber; funktional wie PHP's `isset($env[$key])`.
        if let simulated = environment[simulateDeviceEnvKey]?.lowercased() {
            return simulated == "macbook"
        }

        // 2) Hardware-Modell lesen.
        let model = modelReader.readModelIdentifier()

        // 3) Alt-Naming: enthält den Substring "MacBook" (case-sensitive).
        //    Fängt MacBookAir*, MacBookPro*, MacBook* ab.
        if model.contains("MacBook") {
            return true
        }

        // 4) Neu-Naming: generisches "Mac<Zahl>,<Zahl>" wie "Mac16,12".
        //    `#"..."#` ist ein Raw-String (keine \\-Escape-Hölle für Regex).
        //    Bei diesem Muster entscheidet die Batterie.
        if model.range(of: #"^Mac\d+,\d+$"#, options: .regularExpression) != nil {
            return powerQuery.hasInternalBattery()
        }

        // 5) Alles andere (Macmini*, iMac*, MacStudio*, MacPro*, leer, unbekannt):
        //    konservativ ablehnen.
        return false
    }
}
