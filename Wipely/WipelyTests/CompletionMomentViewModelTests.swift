//
//  CompletionMomentViewModelTests.swift
//  WipelyTests
//
//  Tests für CompletionMomentViewModel: Show/Dismiss-Lebenszyklus und
//  Auto-Dismiss nach Ablauf.
//

import Testing
import Foundation
@testable import Wipely


@Suite("CompletionMomentViewModel — Lebenszyklus")
@MainActor
struct CompletionMomentViewModelTests {

    @Test("Initial nicht sichtbar")
    func initiallyHidden() {
        let vm = CompletionMomentViewModel()
        #expect(vm.isVisible == false)
        #expect(vm.sessionNumber == 0)
    }

    @Test("show() macht sichtbar und setzt Session-Nummer")
    func showSetsVisible() {
        let vm = CompletionMomentViewModel(displayDuration: 60)  // lang, damit nichts auto-dismisst
        vm.show(sessionNumber: 7)

        #expect(vm.isVisible == true)
        #expect(vm.sessionNumber == 7)
    }

    @Test("dismiss() blendet sofort aus")
    func dismissHides() {
        let vm = CompletionMomentViewModel(displayDuration: 60)
        vm.show(sessionNumber: 1)

        vm.dismiss()
        #expect(vm.isVisible == false)
    }

    @Test("Doppeltes show() überschreibt Session-Nummer")
    func secondShowReplacesNumber() {
        let vm = CompletionMomentViewModel(displayDuration: 60)
        vm.show(sessionNumber: 1)
        vm.show(sessionNumber: 42)

        #expect(vm.isVisible == true)
        #expect(vm.sessionNumber == 42)
    }

    @Test("Auto-Dismiss nach Ablauf der Display-Dauer", .timeLimit(.minutes(1)))
    func autoDismiss() async throws {
        let vm = CompletionMomentViewModel(displayDuration: 0.15)
        vm.show(sessionNumber: 1)
        #expect(vm.isVisible == true)

        // Zeit großzügig über der displayDuration, damit der Timer
        // zuverlässig gefeuert und die dismiss-Task abgearbeitet ist.
        try await Task.sleep(for: .milliseconds(500))

        #expect(vm.isVisible == false)
    }
}
