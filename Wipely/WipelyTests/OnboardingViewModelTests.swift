//
//  OnboardingViewModelTests.swift
//  WipelyTests
//
//  Unit-Tests für OnboardingViewModel: Step-Navigation, Completion-Flag.
//

import Testing
import Foundation
@testable import Wipely


@Suite("OnboardingViewModel — Navigation + Completion")
@MainActor
struct OnboardingViewModelTests {

    @Test("Startet im Welcome-Step")
    func initialStep() {
        let vm = OnboardingViewModel()
        #expect(vm.currentStep == .welcome)
        #expect(vm.isAtLastStep == false)
    }

    @Test("next() schaltet durch alle Steps")
    func nextProgresses() {
        let vm = OnboardingViewModel()

        vm.next()
        #expect(vm.currentStep == .language)

        vm.next()
        #expect(vm.currentStep == .appearance)

        vm.next()
        #expect(vm.currentStep == .permission)

        vm.next()
        #expect(vm.currentStep == .autostart)

        vm.next()
        #expect(vm.currentStep == .ready)
        #expect(vm.isAtLastStep == true)
    }

    @Test("next() am letzten Step ist No-Op")
    func nextAtEndIsNoOp() {
        let vm = OnboardingViewModel()
        vm.next(); vm.next(); vm.next(); vm.next(); vm.next()  // bei .ready (5 × next)

        vm.next()
        #expect(vm.currentStep == .ready)
    }

    @Test("back() geht schrittweise zurück")
    func backGoesBack() {
        let vm = OnboardingViewModel()
        vm.next(); vm.next(); vm.next(); vm.next()  // bei .autostart (4 × next)

        vm.back()
        #expect(vm.currentStep == .permission)

        vm.back()
        #expect(vm.currentStep == .appearance)

        vm.back()
        #expect(vm.currentStep == .language)

        vm.back()
        #expect(vm.currentStep == .welcome)
    }

    @Test("back() am Anfang ist No-Op")
    func backAtStartIsNoOp() {
        let vm = OnboardingViewModel()

        vm.back()
        #expect(vm.currentStep == .welcome)
    }

    @Test("complete() setzt hasCompletedOnboarding auf true")
    func completeSetsFlag() {
        // Frisches UserDefaults-Setup, damit kein Residuum reinspielt
        let key = "de.jeskekox.Wipely.settings.hasCompletedOnboarding"
        UserDefaults.standard.removeObject(forKey: key)

        let settings = AppSettings()
        #expect(settings.hasCompletedOnboarding == false)

        let vm = OnboardingViewModel()
        vm.complete(settings: settings)

        #expect(settings.hasCompletedOnboarding == true)

        UserDefaults.standard.removeObject(forKey: key)
    }

    @Test("Step.displayIndex ist 1-basiert")
    func displayIndex() {
        #expect(OnboardingViewModel.Step.welcome.displayIndex == 1)
        #expect(OnboardingViewModel.Step.language.displayIndex == 2)
        #expect(OnboardingViewModel.Step.ready.displayIndex == 6)
        #expect(OnboardingViewModel.Step.totalCount == 6)
    }
}
