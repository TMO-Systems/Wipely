//
//  InputBlocker.swift
//  Wipely › Core › InputBlocker
//
//  Das Herzstück von Wipely: blockiert alle Keyboard- und Mouse-Events auf
//  Session-Ebene, solange der Blocker aktiv ist. Genutzt ab M1.5 (Schnell-
//  reinigung), M2.2 (Rundum-Pflege) und M2.5 (Skip-Gesten via externer Geräte).
//
//  WARUM CGEVENT TAP?
//  macOS bietet mehrere Schichten, um Eingaben abzufangen. Wir nutzen
//  `cgSessionEventTap`: Session-Level, läuft ohne Root-Rechte, App-Store-
//  konform. Der `cgHIDEventTap` wäre eine Ebene tiefer (Hardware-Interface),
//  bräuchte aber Root-Privileges und wäre im App-Store-Review ein Problem.
//
//  WICHTIGE C-API-DETAILS, DIE SWIFT NERVIG MACHEN:
//
//  1. `CGEventTapCallBack` muss ein `@convention(c)`-Funktionszeiger sein —
//     eine reine C-Funktion ohne Swift-Closure-Capture. Das heißt: der
//     Callback kann KEIN `self` und KEINE Swift-Variablen aus dem Umfeld
//     nutzen. State muss über den `UnsafeMutableRawPointer`-Parameter
//     übergeben werden. Für unseren Fall (alles blockieren) brauchen wir
//     keinen State — der Callback gibt einfach immer `nil` zurück.
//
//  2. `CFMachPort` und `CFRunLoopSource` sind Core-Foundation-Typen.
//     Core Foundation nutzt manuelles Memory-Management; Swift integriert
//     sich über `Unmanaged<T>` und automatisches Bridging. In unserem
//     Code werden CF-Objekte über ARC verwaltet, weil wir sie in `var`-
//     Properties speichern.
//
//  3. CGEventTap wird vom Kernel automatisch aufgehoben, wenn der Prozess
//     stirbt. Damit ist garantiert: selbst wenn Wipely abstürzt, bleibt die
//     Tastatur nicht blockiert. Zusätzlich installieren wir Signal-Handler
//     (SIGTERM/SIGINT/SIGHUP), um auch bei sauberen Kill-Signalen schnell
//     zu terminieren.
//
//  CALLBACK-DETAIL:
//  Return-Value des Callbacks = `Unmanaged<CGEvent>?`
//    - `nil` zurückgeben  → Event wird blockiert (von keiner App mehr gesehen)
//    - Unmanaged zurückgeben → Event geht durch
//  Wir wollen IMMER blockieren, also immer `nil`.
//

import Foundation
import CoreGraphics
import ApplicationServices  // AXIsProcessTrusted
import os


// MARK: - Protokoll

/// Die abstrakte Fähigkeit „Eingaben blockieren". Protokoll-basiert, damit
/// das MainWindowViewModel (und spätere Cleaning-Flows) einen Mock in Tests
/// injizieren können — der echte CGEventTap ist nicht unit-testbar.
protocol InputBlocking {

    /// `true`, wenn aktuell ein Event-Tap aktiv ist.
    var isActive: Bool { get }

    /// Startet den Blocker. Wirft `InputBlockerError`, wenn die Permission
    /// fehlt oder der Tap nicht erzeugt werden kann.
    func start() throws

    /// Stoppt den Blocker und hebt den Event-Tap sauber auf. Idempotent:
    /// mehrfacher Aufruf ist ein No-Op.
    func stop()
}


// MARK: - Error-Typen

enum InputBlockerError: Error, Equatable {
    /// Die App hat keine Accessibility-Permission. Start kann nicht laufen.
    case noAccessibilityPermission

    /// `CGEvent.tapCreate` hat `nil` geliefert — meist weil Permission fehlt,
    /// oder weil die Event-Mask ungültig ist.
    case tapCreationFailed

    /// `CFMachPortCreateRunLoopSource` hat `nil` geliefert — sollte praktisch
    /// nie passieren, aber defensiv behandelt.
    case runLoopSourceCreationFailed
}


// MARK: - Callback (C-Function-Pointer)

/// Der Event-Tap-Callback. Reine C-Funktion, KEIN Swift-Closure-Capture.
///
/// Wir blockieren ALLE Events, für die der Tap registriert ist (Keyboard +
/// Mouse). Daher immer `nil` zurückgeben. In späteren Phasen (M2.5) könnten
/// wir hier Skip-Gesten von externen Geräten unterscheiden — dann würde der
/// Callback State brauchen, den wir über `userInfo` injizieren.
///
/// `@convention(c)` macht aus dem Closure einen echten C-Function-Pointer,
/// wie ihn die CGEventTap-API erwartet.
private let blockingCallback: CGEventTapCallBack = { _, _, _, _ in
    return nil
}


// MARK: - Signal-Handler (C-Funktion, async-signal-safe)

/// Wird bei SIGTERM/SIGINT/SIGHUP aufgerufen. MUSS async-signal-safe sein —
/// das schließt praktisch alle Swift-Operationen aus. `_exit()` ist safe
/// und beendet den Prozess sofort, ohne atexit-Handler zu triggern. Der
/// Kernel räumt dann CGEventTap automatisch auf → Tastatur frei.
private let signalHandler: @convention(c) (Int32) -> Void = { signal in
    _exit(signal)
}


// MARK: - Produktions-Implementierung

/// Echter CGEventTap-basierter Blocker. Nur auf MacBooks sinnvoll
/// (Desktop-Macs haben eh kein internes Trackpad — dort fiele der Tap
/// zwar auf externe Geräte, ist aber nicht unser Usecase).
///
/// `@MainActor` garantiert, dass `start()` und `stop()` auf dem Main-Thread
/// laufen. Der CFRunLoopSource wird dann in den Main-RunLoop eingehängt —
/// wo die meisten GUI-Apps ihre Events verarbeiten.
@MainActor
final class SystemInputBlocker: InputBlocking {

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    private(set) var isActive: Bool = false

    /// Event-Mask: ALLES, was der Session-Tap überhaupt sehen kann.
    /// `~0` (alle Bits gesetzt) entspricht Apple's offizieller Konstante
    /// `kCGEventMaskForAllEvents` und ist der zuverlässigste Weg, auch
    /// Gesten-Events (Pinch, 3-Finger-Wisch etc.) abzufangen.
    private static let blockedEventsMask: CGEventMask = ~0


    func start() throws {
        guard !isActive else {
            // Idempotenz: schon aktiv, kein Fehler, einfach ignorieren.
            return
        }

        // Pre-Flight: ohne Accessibility-Permission würde tapCreate nur
        // nil liefern — wir fangen's früher mit klarerem Error ab.
        guard AXIsProcessTrusted() else {
            throw InputBlockerError.noAccessibilityPermission
        }

        // Tap erzeugen. `.cgSessionEventTap` = Session-Ebene (nicht HID),
        // `.headInsertEventTap` = unser Tap kommt ZUERST dran (vor anderen
        // Apps), `.defaultTap` = wir dürfen Events modifizieren/blockieren.
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: Self.blockedEventsMask,
            callback: blockingCallback,
            userInfo: nil
        ) else {
            throw InputBlockerError.tapCreationFailed
        }

        // Run-Loop-Source erzeugen — das Bindeglied zwischen dem Mach-Port
        // (dem Tap) und dem RunLoop, der Events dispatched.
        guard let source = CFMachPortCreateRunLoopSource(
            kCFAllocatorDefault,
            tap,
            0
        ) else {
            throw InputBlockerError.runLoopSourceCreationFailed
        }

        // Source in den Main-RunLoop einhängen. `.commonModes` heißt:
        // wirksam sowohl im Standard-Modus als auch während Modal-Dialogen,
        // Scroll-Gesten etc. Dadurch bleibt der Tap robust gegen UI-Zustände.
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)

        // Tap aktivieren (created tap ist initial disabled).
        CGEvent.tapEnable(tap: tap, enable: true)

        // State merken für späteres stop().
        self.eventTap = tap
        self.runLoopSource = source
        self.isActive = true

        // Mouse-Cursor-Position vom Mausgerät entkoppeln + Cursor komplett
        // ausblenden.
        //
        // Warum BEIDES?
        //   - CGAssociateMouseAndMouseCursorPosition(0) sollte den Cursor
        //     einfrieren, aber macOS 26 rendert manche Mausbewegungen
        //     direkt am Event-Tap vorbei im Compositor — der Zeiger zittert.
        //   - CGDisplayHideCursor(CGMainDisplayID()) blendet den Cursor
        //     komplett aus — robust gegen alle Rendering-Wege. Während der
        //     Reinigung will der User ihn sowieso nicht sehen.
        //
        // Beim stop() müssen beide Aktionen exakt invertiert werden
        // (Show + Associate=1), sonst bleibt der Cursor unsichtbar.
        //
        // `boolean_t` ist ein C-Typedef für UInt32. 0 = false, 1 = true.
        CGAssociateMouseAndMouseCursorPosition(0)
        CGDisplayHideCursor(CGMainDisplayID())

        // Signal-Handler installieren als Sicherheitsnetz.
        installSignalHandlers()

        WipelyLogger.input.info("InputBlocker started")
    }


    func stop() {
        guard isActive else {
            // Idempotenz: nicht aktiv → nichts zu tun.
            return
        }

        // Tap deaktivieren (Events fliegen wieder durch).
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }

        // Source aus dem RunLoop entfernen.
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .commonModes)
        }

        // Swift-ARC gibt die CF-Objekte frei, sobald wir die Referenzen
        // auf nil setzen.
        eventTap = nil
        runLoopSource = nil
        isActive = false

        // Gegenoperationen zu start(): erst Cursor wieder einblenden,
        // DANN Association wiederherstellen. Reihenfolge wichtig —
        // CGDisplayShowCursor muss vor Associate kommen, sonst blinkt
        // der Cursor einen Moment an der falschen Stelle.
        CGDisplayShowCursor(CGMainDisplayID())
        CGAssociateMouseAndMouseCursorPosition(1)

        // Signal-Handler zurücksetzen, damit andere Teile der App wieder
        // den Default-Handler bekommen.
        uninstallSignalHandlers()

        WipelyLogger.input.info("InputBlocker stopped")
    }


    // MARK: - Signal-Handling (Sicherheitsnetz)

    private func installSignalHandlers() {
        signal(SIGTERM, signalHandler)
        signal(SIGINT,  signalHandler)
        signal(SIGHUP,  signalHandler)
    }

    private func uninstallSignalHandlers() {
        // SIG_DFL = Default-Handler des Systems (i.d.R. Prozess beenden).
        signal(SIGTERM, SIG_DFL)
        signal(SIGINT,  SIG_DFL)
        signal(SIGHUP,  SIG_DFL)
    }
}
