//
//  CleaningSessionTests.swift
//  WipelyTests
//
//  Tests für das CleaningSession-Model und den SwiftDataSessionStore.
//
//  Für die Store-Tests nutzen wir einen IN-MEMORY ModelContainer —
//  die DB lebt nur im Test-Prozess, kein Disk-IO, keine Interferenzen
//  mit der echten App-DB. Jeder Test bekommt eine frische DB.
//

import Testing
import Foundation
import SwiftData
@testable import Wipely


// MARK: - Model-Tests

@Suite("CleaningSession — Model")
struct CleaningSessionModelTests {

    @Test("Init setzt alle Properties korrekt")
    func initSetsProperties() {
        let now = Date()
        let session = CleaningSession(
            startedAt: now,
            duration: 60,
            preset: "quickClean",
            completed: true
        )

        #expect(session.startedAt == now)
        #expect(session.duration == 60)
        #expect(session.preset == "quickClean")
        #expect(session.completed == true)
    }

    @Test("Default-Init erzeugt eine eindeutige UUID")
    func initGeneratesUUID() {
        let session1 = CleaningSession(
            startedAt: Date(),
            duration: 60,
            preset: "quickClean",
            completed: true
        )
        let session2 = CleaningSession(
            startedAt: Date(),
            duration: 60,
            preset: "quickClean",
            completed: true
        )

        #expect(session1.id != session2.id)
    }
}


// MARK: - Store-Tests

@Suite("SwiftDataSessionStore")
@MainActor
struct SwiftDataSessionStoreTests {

    /// Hilfsfunktion: baut einen frischen In-Memory-Store für jeden Test.
    /// So verseuchen sich Tests nicht gegenseitig.
    private func makeStore() throws -> SwiftDataSessionStore {
        let schema = Schema([CleaningSession.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        let context = ModelContext(container)
        return SwiftDataSessionStore(context: context)
    }

    @Test("Save + FetchAll liefert genau das gespeicherte Element")
    func saveAndFetch() throws {
        let store = try makeStore()

        let session = CleaningSession(
            startedAt: Date(),
            duration: 60,
            preset: "quickClean",
            completed: true
        )
        try store.save(session)

        let fetched = try store.fetchAll()
        #expect(fetched.count == 1)
        #expect(fetched.first?.preset == "quickClean")
        #expect(fetched.first?.completed == true)
    }

    @Test("FetchAll sortiert nach startedAt absteigend (neueste zuerst)")
    func fetchAllSortedByDate() throws {
        let store = try makeStore()

        let older = CleaningSession(
            startedAt: Date(timeIntervalSinceNow: -3600),  // vor 1h
            duration: 60, preset: "quickClean", completed: true
        )
        let newer = CleaningSession(
            startedAt: Date(),
            duration: 60, preset: "fullClean", completed: true
        )

        try store.save(older)
        try store.save(newer)

        let fetched = try store.fetchAll()
        #expect(fetched.count == 2)
        #expect(fetched[0].preset == "fullClean")  // neuer = erste
        #expect(fetched[1].preset == "quickClean")
    }

    @Test("Empty store gibt leeres Array")
    func emptyStore() throws {
        let store = try makeStore()
        let fetched = try store.fetchAll()
        #expect(fetched.isEmpty)
    }
}
