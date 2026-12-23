//
//  SchemaMigrationTests.swift
//  WipelyTests
//
//  Tests rund um Schema-Versioning und Migrations-Plan. Stand v1 —
//  die Sache testen wir ohne echte Migration, aber mit dem Ziel:
//  sicherstellen, dass der `WipelyMigrationPlan` korrekt verdrahtet ist
//  und Roundtrip save → fetch funktioniert. Sobald v2 kommt, erweitern
//  wir diese Datei um echte Migrations-Tests.
//

import Testing
import Foundation
import SwiftData
@testable import Wipely


@Suite("Schema-Migration — v1 + Plan-Struktur")
@MainActor
struct SchemaMigrationTests {

    @Test("SchemaV1 listet alle drei Persistenz-Modelle")
    func schemaListsModels() {
        let models = WipelySchemaV1.models
        let names = Set(models.map { String(describing: $0) })

        #expect(names.contains("CleaningSession"))
        #expect(names.contains("UserPreset"))
        #expect(names.contains("UserPhaseStep"))
    }

    @Test("SchemaV1 hat Version 1.0.0")
    func schemaVersion() {
        #expect(WipelySchemaV1.versionIdentifier == Schema.Version(1, 0, 0))
    }

    @Test("MigrationPlan enthält v1 als bekannte Schema")
    func migrationPlanSchemas() {
        let schemas = WipelyMigrationPlan.schemas
        #expect(schemas.count == 1)
        // Zwei `any VersionedSchema.Type`-Werte über ObjectIdentifier-
        // Gleichheit vergleichen, weil sich Protokoll-Werte nicht direkt
        // vergleichen lassen.
        #expect(ObjectIdentifier(schemas[0]) == ObjectIdentifier(WipelySchemaV1.self))
    }

    @Test("MigrationPlan hat keine Stages bei nur einer Version")
    func migrationPlanStagesEmpty() {
        #expect(WipelyMigrationPlan.stages.isEmpty)
    }

    @Test("In-Memory-Container mit Plan erlaubt save + fetch (Roundtrip)")
    func containerRoundtrip() throws {
        let schema = Schema(versionedSchema: WipelySchemaV1.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(
            for: schema,
            migrationPlan: WipelyMigrationPlan.self,
            configurations: config
        )

        let context = container.mainContext

        // Test-Daten: eine Session, ein Preset mit einer Phase.
        let session = CleaningSession(
            startedAt: Date(),
            duration: 60,
            preset: "Schnellreinigung",
            completed: true
        )
        context.insert(session)

        let preset = UserPreset(name: "Test", subtitle: "Sub", iconName: "drop.fill")
        context.insert(preset)
        let phase = UserPhaseStep(kind: .tastatur, duration: 45, order: 0)
        context.insert(phase)
        phase.preset = preset

        try context.save()

        let fetchedSessions = try context.fetch(FetchDescriptor<CleaningSession>())
        let fetchedPresets = try context.fetch(FetchDescriptor<UserPreset>())

        #expect(fetchedSessions.count == 1)
        #expect(fetchedSessions.first?.preset == "Schnellreinigung")

        #expect(fetchedPresets.count == 1)
        #expect(fetchedPresets.first?.phases?.count == 1)
        #expect(fetchedPresets.first?.phases?.first?.kind == .tastatur)
    }
}
