//
//  SessionStore.swift
//  Wipely › Core › Persistence
//
//  Repository-Schicht zwischen SwiftData und der ViewModel-Welt.
//  Hält die `ModelContext`-Referenz und bietet eine schmale, testbare
//  API zum Speichern und Abfragen von CleaningSessions.
//
//  WARUM EIN PROTOCOL HIER?
//  Damit ViewModel-Tests einen Mock-Store injizieren können, ohne einen
//  echten SwiftData-Container aufsetzen zu müssen. Der echte
//  `SwiftDataSessionStore` wird in der App verwendet; Tests nutzen den
//  `MockSessionStore` (in den Test-Files).
//

import Foundation
import SwiftData
import os


// MARK: - Protokoll

/// Abstrahiertes Interface für das Speichern und Lesen von
/// Cleaning-Sessions.
@MainActor
protocol SessionStoring {

    /// Fügt eine neue Session ein und persistiert sie sofort.
    /// Throws bei Datenbank-Fehlern (Schema-Mismatch, Disk-Full etc.).
    func save(_ session: CleaningSession) throws

    /// Liefert alle gespeicherten Sessions, sortiert nach startedAt
    /// absteigend (neueste zuerst).
    func fetchAll() throws -> [CleaningSession]
}


// MARK: - Produktions-Implementierung

/// SwiftData-backed Implementierung. ModelContext kommt vom App-weiten
/// ModelContainer (via @Environment im SwiftUI-Layer).
@MainActor
final class SwiftDataSessionStore: SessionStoring {

    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    func save(_ session: CleaningSession) throws {
        // `insert` registriert das Model beim Context (in-memory);
        // `save` flushed die Änderungen auf die Disk.
        context.insert(session)
        try context.save()
        WipelyLogger.persistence.info(
            "Session gespeichert: preset=\(session.preset, privacy: .public), completed=\(session.completed, privacy: .public), duration=\(Int(session.duration), privacy: .public)s"
        )
    }

    func fetchAll() throws -> [CleaningSession] {
        // FetchDescriptor ist SwiftData's typisierter Query-DSL.
        // SortDescriptor(\.startedAt, order: .reverse) = Neueste zuerst.
        let descriptor = FetchDescriptor<CleaningSession>(
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        return try context.fetch(descriptor)
    }
}
