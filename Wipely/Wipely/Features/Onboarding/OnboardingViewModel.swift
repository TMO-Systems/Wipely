//
//  OnboardingViewModel.swift
//  Wipely › Features › Onboarding
//
//  ViewModel des Onboarding-Wizards. Hält den aktuellen Step, gibt Zugriff
//  auf Step-Navigation und weiß, wann das Onboarding abgeschlossen werden
//  kann.
//
//  STEPS
//  Sechs Schritte, strikt linear:
//    1. .welcome     — Vision + Begrüßung
//    2. .language    — Sprach-Auswahl (Default: System)
//    3. .appearance  — Hell/Dunkel-Auswahl + Farbschema (Default: System + Mint)
//    4. .permission  — Accessibility-Berechtigung (blockierend bis erteilt)
//    5. .autostart   — Autostart opt-in (optional, Überspringen ok)
//    6. .ready       — „Du bist bereit" — Klick auf Fertig schließt Wizard
//
//  NAVIGATION
//  - next()/back() bewegen den Cursor. Step-2 darf nur verlassen werden,
//    wenn die Permission tatsächlich erteilt ist — die View prüft das und
//    deaktiviert den Weiter-Button entsprechend.
//  - complete() setzt AppSettings.hasCompletedOnboarding = true, danach
//    routet RootView automatisch weiter.
//

import Foundation
import os


@MainActor
@Observable
final class OnboardingViewModel {

    // MARK: Step-Definition

    /// Lineare Wizard-Steps. rawValue = Reihenfolge, `nonisolated` damit
    /// die pure Enum-Logik (allCases, rawValue) ohne MainActor aufrufbar ist.
    enum Step: Int, CaseIterable {
        case welcome    = 0
        case language   = 1
        case appearance = 2
        case permission = 3
        case autostart  = 4
        case ready      = 5

        nonisolated var displayIndex: Int { rawValue + 1 }
        nonisolated static var totalCount: Int { Self.allCases.count }
    }


    // MARK: Observable State

    private(set) var currentStep: Step = .welcome


    // MARK: Navigation

    /// Geht zum nächsten Step. Kein Effekt, wenn bereits am Ende.
    /// Die View entscheidet, ob der Button überhaupt aktiviert ist
    /// (z.B. Permission muss erteilt sein, um .permission zu verlassen).
    func next() {
        guard let nextStep = Step(rawValue: currentStep.rawValue + 1) else {
            WipelyLogger.ui.info("Onboarding: next() am letzten Step — ignoriert")
            return
        }
        WipelyLogger.ui.info(
            "Onboarding: \(self.currentStep.rawValue, privacy: .public) → \(nextStep.rawValue, privacy: .public)"
        )
        currentStep = nextStep
    }

    /// Geht einen Step zurück. Kein Effekt, wenn bereits am Anfang.
    func back() {
        guard let prevStep = Step(rawValue: currentStep.rawValue - 1) else { return }
        currentStep = prevStep
    }

    /// Ob der Weiter-Button auf dem aktuellen Step grundsätzlich
    /// klickbar wäre. Die View kombiniert das noch mit externen Bedingungen
    /// (z.B. Permission-Granted-State).
    var isAtLastStep: Bool { currentStep == .ready }


    // MARK: Completion

    /// Schließt das Onboarding ab, indem der Settings-Flag gesetzt wird.
    /// Ab dem nächsten Render-Zyklus zeigt RootView den MainWindowView
    /// (oder PermissionGate, falls zwischenzeitlich revoked).
    func complete(settings: AppSettings) {
        WipelyLogger.ui.info("Onboarding abgeschlossen")
        settings.hasCompletedOnboarding = true
    }
}
