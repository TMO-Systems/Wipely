//
//  MainWindowViewModelTests.swift
//  WipelyTests
//
//  Tests für das Hauptfenster-ViewModel nach der Umstellung auf
//  SwiftData-basierte Presets (Preset-Editor-Milestone).
//

import Testing
@testable import Wipely


// MARK: - MainWindowViewModel

@Suite("MainWindowViewModel")
@MainActor
struct MainWindowViewModelTests {

    @Test("selectedPreset startet nil (bis @Query aus SwiftData befüllt)")
    func defaultPresetIsNil() {
        let viewModel = MainWindowViewModel()
        #expect(viewModel.selectedPreset == nil)
    }

    @Test("canStart ist initial true")
    func canStartInitiallyTrue() {
        let viewModel = MainWindowViewModel()
        #expect(viewModel.canStart == true)
    }

    @Test("startCleaning ohne Preset ist No-Op")
    func startCleaningWithoutPresetIsNoOp() {
        let viewModel = MainWindowViewModel()
        // Kein Preset gesetzt → startCleaning() soll nichts tun
        viewModel.startCleaning()
        #expect(viewModel.canStart == true)
    }
}


// MARK: - Preset-Raw-String-Bridge

@Suite("Phase — Raw-String-Roundtrip")
struct PhaseRawStringTests {

    @Test("Jede Phase hat einen eindeutigen Raw-String")
    func uniqueRawStrings() {
        let raws = Phase.allCases.map(\.rawStringValue)
        #expect(Set(raws).count == raws.count)
    }

    @Test("Raw-String Roundtrip erhält das Phase-Kind")
    func roundtrip() {
        for phase in Phase.allCases {
            let raw = phase.rawStringValue
            let back = Phase(rawStringValue: raw)
            #expect(back == phase)
        }
    }

    @Test("Unbekannter Raw-String liefert nil")
    func unknownRawReturnsNil() {
        #expect(Phase(rawStringValue: "touchbar") == nil)
        #expect(Phase(rawStringValue: "") == nil)
    }
}
