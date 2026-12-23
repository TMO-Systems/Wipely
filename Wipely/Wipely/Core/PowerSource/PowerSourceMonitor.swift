//
//  PowerSourceMonitor.swift
//  Wipely › Core › PowerSource
//
//  Erkennt einen kompletten Ladekabel-Zyklus: User zieht das Kabel UND
//  steckt's innerhalb eines kurzen Zeitfensters (5 Sekunden) wieder ein.
//  Feuert dann einen Callback, den der MainWindowViewModel zum vorzeitigen
//  Beenden der Reinigung nutzt.
//
//  WARUM IOPS UND NICHT IOPMCPU ODER SONSTIGE?
//  IOPS = IOKit Power Source API — öffentlich, Sandbox-safe, läuft ohne
//  Root-Rechte, App-Store-konform. Apple's offizieller Weg.
//
//  DEBOUNCE / WACKELKONTAKT-SCHUTZ
//  Das 5-Sekunden-Fenster ist großzügig genug, dass ein bewusster
//  "Zieh-und-Stecker"-Zyklus zuverlässig erkannt wird, aber kurz genug,
//  dass ein gelegentliches Wackeln am MagSafe nicht die Reinigung abbricht.
//
//  CALLBACK VIA C-FUNKTIONSZEIGER
//  Wie bei CGEventTap (M1.4) ist die IOPS-Callback-API eine reine
//  C-Funktion. Wir übergeben uns selbst per UnsafeMutableRawPointer
//  ("context") und dispatchen zurück auf den MainActor für State-Updates.
//

import Foundation
import IOKit.ps
import os


// MARK: - Protocol

@MainActor
protocol PowerSourceMonitoring {

    /// Ob aktuell ein Monitoring läuft.
    var isMonitoring: Bool { get }

    /// Startet das Lauschen auf Power-Source-Changes. Der Callback wird
    /// aufgerufen, sobald der User einen kompletten Unplug-Plug-Zyklus
    /// innerhalb des 5-Sekunden-Fensters vollzieht.
    /// Idempotent: mehrfacher Aufruf hat keinen Effekt.
    func startMonitoring(onCycle: @escaping @MainActor () -> Void)

    /// Stoppt das Monitoring und gibt alle Ressourcen frei.
    /// Idempotent.
    func stopMonitoring()
}


// MARK: - Produktions-Implementierung

@MainActor
final class SystemPowerSourceMonitor: PowerSourceMonitoring {

    /// Das Fenster, in dem ein Plug nach einem Unplug als "Zyklus" zählt.
    private let cycleWindow: TimeInterval = 5.0

    private var runLoopSource: CFRunLoopSource?
    private var onCycleCallback: (@MainActor () -> Void)?
    private var lastUnplugTime: Date?
    private var lastKnownState: PowerState = .ac

    private(set) var isMonitoring: Bool = false


    // MARK: - Internal Types

    private enum PowerState: Equatable {
        case ac       // am Netz (Kabel drin)
        case battery  // nicht am Netz (Kabel raus oder kein Netzteil)
    }


    // MARK: - Public API

    func startMonitoring(onCycle: @escaping @MainActor () -> Void) {
        guard !isMonitoring else { return }

        self.onCycleCallback = onCycle
        self.lastKnownState = readCurrentPowerState()

        // Context ist eine raw pointer auf self — der C-Callback bekommt sie
        // und castet sie zurück. Unretained, weil wir den Monitor selbst halten.
        let context = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())

        // C-Callback: wird vom IOKit-RunLoop aufgerufen, wenn sich irgendeine
        // Power-Source ändert. Wir dispatchen zurück auf MainActor.
        let callback: IOPowerSourceCallbackType = { context in
            guard let context else { return }
            let monitor = Unmanaged<SystemPowerSourceMonitor>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor in
                monitor.handlePowerSourceChange()
            }
        }

        // IOPSNotificationCreateRunLoopSource liefert eine CFRunLoopSource,
        // die wir in den Main-RunLoop einhängen müssen.
        guard let source = IOPSNotificationCreateRunLoopSource(callback, context)?.takeRetainedValue() else {
            WipelyLogger.power.error("IOPSNotificationCreateRunLoopSource fehlgeschlagen")
            return
        }

        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
        self.runLoopSource = source
        self.isMonitoring = true

        WipelyLogger.power.info(
            "PowerSource-Monitor aktiv (state=\(String(describing: self.lastKnownState), privacy: .public))"
        )
    }

    func stopMonitoring() {
        guard isMonitoring else { return }

        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .commonModes)
        }

        runLoopSource = nil
        onCycleCallback = nil
        lastUnplugTime = nil
        lastKnownState = .ac
        isMonitoring = false

        WipelyLogger.power.info("PowerSource-Monitor gestoppt")
    }


    // MARK: - Private Helpers

    /// Wird vom C-Callback aufgerufen, wenn sich die Power-Source ändert.
    /// Bestimmt: Unplug-Event oder Plug-Event, und feuert bei einem
    /// vollständigen Zyklus den Callback.
    private func handlePowerSourceChange() {
        let newState = readCurrentPowerState()
        defer { lastKnownState = newState }

        // Wenn sich nichts geändert hat: ignorieren.
        guard newState != lastKnownState else { return }

        let now = Date()

        switch (lastKnownState, newState) {
        case (.ac, .battery):
            // Kabel gezogen — Timer starten
            lastUnplugTime = now
            WipelyLogger.power.info("Kabel gezogen — \(Int(self.cycleWindow), privacy: .public)s-Fenster offen")

        case (.battery, .ac):
            // Kabel wieder eingesteckt — prüfen, ob rechtzeitig
            guard let unplugTime = lastUnplugTime else {
                // Plug ohne vorheriges Unplug (App gerade gestartet?)
                return
            }

            let elapsed = now.timeIntervalSince(unplugTime)
            if elapsed <= cycleWindow {
                WipelyLogger.power.info(
                    "Ladekabel-Zyklus erkannt (\(Int(elapsed * 1000), privacy: .public)ms)"
                )
                onCycleCallback?()
            } else {
                WipelyLogger.power.info(
                    "Plug zu spät (\(Int(elapsed), privacy: .public)s > \(Int(self.cycleWindow), privacy: .public)s) — kein Zyklus"
                )
            }
            lastUnplugTime = nil

        default:
            break
        }
    }

    /// Liest den aktuellen primären Power-Source-Typ via IOKit.
    /// Fallback auf `.ac`, falls die API unerwartet nil liefert (sollte
    /// nicht passieren, aber defensiv).
    private func readCurrentPowerState() -> PowerState {
        guard let type = IOPSGetProvidingPowerSourceType(nil)?.takeUnretainedValue() as String? else {
            return .ac
        }

        // kIOPSACPowerValue = "AC Power"; kIOPSBatteryPowerValue = "Battery Power"
        if type == (kIOPSACPowerValue as String) {
            return .ac
        } else {
            return .battery
        }
    }
}
