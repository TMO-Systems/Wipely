//
//  CloudKitMetadataCleanerTests.swift
//  WipelyTests
//
//  Regressionstests für den P0-Hotfix 1.0.4: Wipely-Crash auf
//  macOS 26.3.1 wegen NSCloudKitMirroringDelegate-Setup beim
//  Store-Open trotz fehlender Entitlements.
//
//  Wir können nicht direkt einen "echten" CoreData-Crash auslösen
//  (das passiert tief im Apple-Framework). Stattdessen verifizieren
//  wir die VERTEIDIGUNGSLINIE:
//    - Cleaner erkennt verräterische ckAssetFiles
//    - Cleaner verschiebt sie in Quarantäne (nicht löschen — User-Daten)
//    - Cleaner ist idempotent (Marker verhindert Re-Run)
//    - Cleaner crasht nicht bei „nichts zu tun"
//

import Testing
import Foundation
@testable import Wipely


/// `.serialized`: Tests berühren `UserDefaults.standard` (Cleanup-Marker)
/// und das echte Filesystem unter Application Support — sequentiell.
@Suite("CloudKit-Metadata-Cleaner — P0-Hotfix 1.0.4", .serialized)
@MainActor
struct CloudKitMetadataCleanerTests {

    private func cleanupMarker() {
        CloudKitMetadataCleaner.resetForTesting()
    }


    @Test("Cleaner ist sicher, wenn keine Spuren existieren")
    func cleanerOnEmptyFileSystem() {
        cleanupMarker()

        // Erwartung: kein Crash, kein Throw, Marker wird gesetzt.
        CloudKitMetadataCleaner.sanitizeIfNeeded()

        let markerSet = UserDefaults.standard.bool(
            forKey: "de.jeskekox.Wipely.cloudkit.cleanup.completed.v1"
        )
        #expect(markerSet, "Cleanup-Marker MUSS gesetzt sein, damit Re-Runs no-op sind")

        cleanupMarker()
    }


    @Test("Idempotenz: zweiter Aufruf ist no-op (kein Filesystem-Touch)")
    func cleanerIsIdempotent() {
        cleanupMarker()

        // Erster Aufruf: setzt Marker.
        CloudKitMetadataCleaner.sanitizeIfNeeded()
        let firstRunMarker = UserDefaults.standard.bool(
            forKey: "de.jeskekox.Wipely.cloudkit.cleanup.completed.v1"
        )
        #expect(firstRunMarker == true)

        // Zweiter Aufruf: muss frühzeitig zurückkehren, Marker bleibt.
        CloudKitMetadataCleaner.sanitizeIfNeeded()
        let secondRunMarker = UserDefaults.standard.bool(
            forKey: "de.jeskekox.Wipely.cloudkit.cleanup.completed.v1"
        )
        #expect(secondRunMarker == true)

        cleanupMarker()
    }


    @Test("Cleaner erkennt + verschiebt fingierten ckAssetFiles-Ordner")
    func cleanerMovesCloudKitArtifacts() throws {
        cleanupMarker()

        let fileManager = FileManager.default
        let appSupport = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let testCKDir = appSupport.appendingPathComponent("ckAssetFiles", isDirectory: true)
        let testStore = appSupport.appendingPathComponent("default.store")

        // Setup: fingiere CloudKit-Artefakte
        try? fileManager.removeItem(at: testCKDir)
        try? fileManager.removeItem(at: testStore)
        try fileManager.createDirectory(at: testCKDir, withIntermediateDirectories: true)
        try "FAKE-STORE-DATA".write(to: testStore, atomically: true, encoding: .utf8)

        #expect(fileManager.fileExists(atPath: testCKDir.path))
        #expect(fileManager.fileExists(atPath: testStore.path))

        // Run cleaner
        CloudKitMetadataCleaner.sanitizeIfNeeded()

        // Erwartung: ckAssetFiles UND .store sind in Quarantäne verschoben
        #expect(!fileManager.fileExists(atPath: testCKDir.path),
                "ckAssetFiles muss in Quarantäne verschoben sein")
        #expect(!fileManager.fileExists(atPath: testStore.path),
                "Wenn ckAssetFiles existierte, muss auch der Store in Quarantäne — sonst weiter crashen")

        // Quarantäne-Verzeichnis sollte den Inhalt jetzt halten
        let quarantine = appSupport
            .appendingPathComponent("Wipely")
            .appendingPathComponent("quarantine")
        let quarantineContents = try fileManager.contentsOfDirectory(at: quarantine, includingPropertiesForKeys: nil)
        #expect(quarantineContents.count >= 2,
                "Quarantäne muss mindestens ckAssetFiles + Store enthalten")

        // Cleanup für nächste Tests
        try? fileManager.removeItem(at: quarantine)
        cleanupMarker()
    }


    @Test("Marker resetten erlaubt erneuten Cleanup-Lauf")
    func resetMarkerForTesting() {
        cleanupMarker()

        // 1. Run — setzt Marker
        CloudKitMetadataCleaner.sanitizeIfNeeded()
        #expect(UserDefaults.standard.bool(forKey: "de.jeskekox.Wipely.cloudkit.cleanup.completed.v1") == true)

        // Reset
        CloudKitMetadataCleaner.resetForTesting()
        #expect(UserDefaults.standard.bool(forKey: "de.jeskekox.Wipely.cloudkit.cleanup.completed.v1") == false)

        // 2. Run — würde wieder laufen
        CloudKitMetadataCleaner.sanitizeIfNeeded()
        #expect(UserDefaults.standard.bool(forKey: "de.jeskekox.Wipely.cloudkit.cleanup.completed.v1") == true)

        cleanupMarker()
    }
}
