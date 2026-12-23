//
//  DisplayDimmer.swift
//  Wipely › Core › Display
//
//  Software-basiertes Display-Dimming über die Gamma-Kurve. Wird während
//  der Display-Reinigungs-Phase (M2.2) + Display-Debug (M2.1) aktiviert,
//  damit der Bildschirm wirklich dunkel ist und Fingerabdrücke sichtbar
//  werden.
//
//  WARUM GAMMA STATT HARDWARE-BRIGHTNESS
//  Apple's offizielle Hardware-Brightness-APIs (DisplayServices,
//  IODisplayGetFloatParameter, kIODisplayBrightnessKey) sind entweder
//  private SPI oder erfordern IOKit-Zugriff, der von der App Sandbox
//  blockiert wird. Ein unsandboxed Helper-Bundle wäre die Alternative —
//  aber das widerspricht Wipely's Privacy-First-Positioning und
//  App-Store-Eignung.
//
//  `CGSetDisplayTransferByFormula` dagegen ist eine public, sandbox-
//  kompatible API. Technisch ändert sie nicht die Hardware-Helligkeit,
//  sondern die Farbkurve — ein Faktor < 1 auf Min + Gamma verdunkelt
//  das Bild optisch drastisch. Für unseren Usecase (Display-Reinigung,
//  Fingerabdrücke erkennen) ist das sogar **besser** als Hardware-Dim:
//  wir können extrem weit runterdimmen (0.1–0.15), was bei Hardware
//  durch Backlight-Sicherheitsminimum oft nicht möglich ist.
//
//  SELBSTKORREKTUR BEI CRASH
//  Falls Wipely crasht, während die Gamma-Table gesetzt ist, macht macOS
//  das beim nächsten Login automatisch rückgängig (`ColorSync` resettet
//  die Gamma-Tables beim Logout). Kein Risiko, den User mit dauerhaft
//  dunklem Display zurückzulassen.
//

import Foundation
import CoreGraphics
import os


/// Einmaliger Safety-Check beim App-Start: setzt die Gamma-Kurven aller
/// Displays zurück auf die ColorSync-Defaults. Falls Wipely beim letzten
/// Lauf gecrasht ist während `SystemDisplayDimmer` aktiv war, könnte
/// theoretisch eine abgedunkelte Kurve aktiv bleiben — macOS räumt das
/// zwar beim Logout auf, aber ein User, der nie aus-/einloggt, säße mit
/// einem dunklen Bildschirm da. Dieser Aufruf ist idempotent und kostet
/// nichts, wenn keine Kurve aktiv war.
@MainActor
enum DisplayDimmerSafety {
    static func restoreOnLaunch() {
        CGDisplayRestoreColorSyncSettings()
        WipelyLogger.app.info("DisplayDimmerSafety: ColorSync-Settings beim Start zurückgesetzt")
    }
}


/// Protokoll, damit Tests und UI einen Mock-Dimmer einschleusen können.
@MainActor
protocol DisplayDimming {
    /// Dimmt das interne Display auf den übergebenen Faktor (0.0 = schwarz,
    /// 1.0 = normale Helligkeit). Ein zweiter Aufruf überschreibt den
    /// ersten; `restore()` am Ende ist Pflicht.
    func dim(to factor: Double)

    /// Stellt die ursprüngliche Gamma-Kurve wieder her.
    func restore()
}


/// Produktions-Implementierung via `CGSetDisplayTransferByFormula`.
@MainActor
final class SystemDisplayDimmer: DisplayDimming {

    /// Ob gerade eine Gamma-Kurve unserer Hand aktiv ist — Schutz gegen
    /// doppelten `restore()` (kein No-Op nötig, aber wir loggen sauber).
    private var isDimmed: Bool = false

    /// Bevorzugt der interne Bildschirm. Falls nicht auffindbar, nehmen
    /// wir den Main-Display — das ist auf einem MacBook in 99 % der Fälle
    /// der interne. Wipely ist ohnehin MacBook-only.
    private var targetDisplayID: CGDirectDisplayID {
        CGMainDisplayID()
    }

    func dim(to factor: Double) {
        let clamped = max(0.0, min(1.0, factor))
        let f = Float(clamped)

        // Formel: R/G/B-Min = 0, R/G/B-Max = factor, Gamma = 1.
        // Resultat: Farbwerte werden vom Normal-Bereich auf [0, factor]
        // gestaucht — optisch ein lineares Dimm-Verhalten.
        let result = CGSetDisplayTransferByFormula(
            targetDisplayID,
            0, f, 1,   // red:   min, max, gamma
            0, f, 1,   // green: min, max, gamma
            0, f, 1    // blue:  min, max, gamma
        )

        if result == .success {
            isDimmed = true
            WipelyLogger.ui.info(
                "DisplayDimmer: gedimmt auf \(clamped, privacy: .public)"
            )
        } else {
            WipelyLogger.ui.error(
                "DisplayDimmer: CGSetDisplayTransferByFormula fehlgeschlagen (Code \(result.rawValue, privacy: .public))"
            )
        }
    }

    func restore() {
        guard isDimmed else { return }

        // CGDisplayRestoreColorSyncSettings setzt die Gamma-Tables aller
        // Displays zurück auf den User-Default (aus ColorSync-Profilen).
        // Klarer und sicherer als selbst eine "Identity"-Kurve zu setzen.
        CGDisplayRestoreColorSyncSettings()
        isDimmed = false
        WipelyLogger.ui.info("DisplayDimmer: Gamma-Kurve wiederhergestellt")
    }
}


/// No-op-Dimmer für Unit-Tests und Previews — oder wenn wir in späteren
/// Versionen per Settings das Display-Dim deaktivierbar machen wollen.
@MainActor
final class NoopDisplayDimmer: DisplayDimming {
    func dim(to factor: Double) {}
    func restore() {}
}
