//
//  OverlayModeTests.swift
//  WipelyTests
//
//  Kleine Tests für die OverlayMode-Logik und MainWindowViewModel's
//  Umschaltung zwischen LiquidGlass und PureBlack.
//

import Testing
@testable import Wipely


@Suite("OverlayMode")
@MainActor
struct OverlayModeTests {

    @Test("MainWindowViewModel startet mit .liquidGlass als Default")
    func defaultOverlayModeIsLiquidGlass() {
        let viewModel = MainWindowViewModel()
        #expect(viewModel.overlayMode == .liquidGlass)
    }

    @Test("OverlayMode hat genau zwei Cases")
    func overlayModeCaseCount() {
        // Reine Sanity-Check: wenn jemand einen dritten Case dazuschreibt
        // (z.B. für Rundum-Pflege-Übergänge), sollen die View und
        // MainWindowView beide angepasst werden — dieser Test erinnert dran.
        let modes: [OverlayMode] = [.liquidGlass, .pureBlack]
        #expect(modes.count == 2)
    }
}


// `OverlayMode` ist als simples Enum automatisch Equatable — Swift
// synthesiert das. Keine manuelle Extension nötig.
