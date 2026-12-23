//
//  SchemaVersions.swift
//  Wipely › Core › Persistence
//
//  SwiftData-Schema-Versionierung + Migrations-Plan. Stand v1.
//
//  WARUM VERSIONED SCHEMA (auch solange es nur eine Version gibt)
//  Ohne Versioning läuft SwiftData mit „Lightweight-Inference" — das
//  reicht für einfache Property-Add/Rename-Fälle, aber für alles
//  darüber hinaus (Daten-Transformationen, Typ-Wechsel, Model-Splits)
//  ist ein expliziter `SchemaMigrationPlan` nötig. Wenn wir den erst
//  später einführen, müsste der v1→v2-Sprung erstmal das existierende
//  Store-Format als v1 deklarieren — und das wiederum setzt voraus,
//  dass v1 als `VersionedSchema` bekannt ist.
//
//  Deshalb führen wir das Versioning jetzt ein, solange es trivial ist:
//  später brauchen User-Installationen keine Sonderbehandlung.
//
//  WIE MAN EINE NEUE VERSION HINZUFÜGT
//  (Hier als Kommentar, damit der Weg dokumentiert ist.)
//
//    1. Die bisherigen Models nicht anfassen. Stattdessen in eine neue
//       `SchemaV2`-Enum typealiasen oder (bei Property-Änderungen) die
//       Models in die Schema-Enums kopieren.
//    2. `WipelyMigrationPlan.schemas` um den neuen Schema erweitern.
//    3. `WipelyMigrationPlan.stages` um einen `MigrationStage.lightweight`
//       (für automatische Migrationen) oder `.custom` (für manuelle
//       Datentransformationen mit `willMigrate`/`didMigrate`-Hooks)
//       erweitern.
//    4. Der `ModelContainer` nimmt dann automatisch den Plan und führt
//       die Stages in Reihenfolge aus.
//

import Foundation
import SwiftData


/// Schema v1 — der Stand zum Launch-Zeitpunkt der App (Phase 3 + vorgezogener
/// Preset-Editor + Unendlichkeits-Modus).
enum WipelySchemaV1: VersionedSchema {

    static var versionIdentifier: Schema.Version { .init(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            CleaningSession.self,
            UserPreset.self,
            UserPhaseStep.self,
        ]
    }
}


/// Migrations-Plan. Enthält alle jemals bestehenden Schema-Versionen und die
/// Stages zwischen ihnen. Stand v1 = leer, weil es noch keine Migration gibt.
enum WipelyMigrationPlan: SchemaMigrationPlan {

    static var schemas: [any VersionedSchema.Type] {
        [WipelySchemaV1.self]
    }

    static var stages: [MigrationStage] {
        // Noch kein Upgrade-Pfad. Wenn v2 dazukommt:
        //   [.lightweight(fromVersion: WipelySchemaV1.self,
        //                 toVersion:   WipelySchemaV2.self)]
        []
    }
}
