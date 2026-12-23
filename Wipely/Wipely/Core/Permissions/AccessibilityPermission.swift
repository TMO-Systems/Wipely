//
//  AccessibilityPermission.swift
//  Wipely › Core › Permissions
//
//  Abstraktion über macOS' Accessibility-Permission („Bedienungshilfen").
//  Wird in M1.4 gebraucht: CGEventTap auf Session-Ebene funktioniert nur,
//  wenn der User uns diesen Zugriff erteilt hat.
//
//  MACOS-SECURITY-MODELL
//  Der User muss die Permission AKTIV in den Systemeinstellungen erteilen.
//  Unsere App kann nur:
//    - den Status abfragen,
//    - einen System-Dialog triggern („App will Bedienungshilfen nutzen"),
//    - die richtige Settings-Seite per Deep-Link öffnen.
//  Die tatsächliche Aktivierung bleibt in der Hand des Users — Privacy-by-
//  Design. Das ist aus Security-Sicht gut, aus UX-Sicht nervig, daher
//  müssen wir den Pfad extra schmerzlos machen (M1.2-View).
//
//  ARCHITEKTUR
//  Wie schon beim DeviceChecker: ein Protocol trennt die abstrakte Idee
//  „Permission-Provider" von der konkreten AX*-Implementation. Tests
//  nutzen einen Mock; Produktion die echte ApplicationServices-API.
//
//  TEST-HOOK
//  Env-Variable `WIPELY_SIMULATE_PERMISSION`:
//      "granted"  → isGranted() == true
//      "denied"   → isGranted() == false
//  (sonst real checken)
//

import Foundation
import ApplicationServices  // AXIsProcessTrusted, AXIsProcessTrustedWithOptions
import AppKit               // NSWorkspace für Deep-Link
import os                   // WipelyLogger-Methoden (.error, .info)


// MARK: - Protocol

/// Quelle für den Permission-Status und zugehörige User-Aktionen.
/// Produktion nutzt SystemAccessibilityPermission (echte AX-Calls);
/// Tests nutzen Mocks, damit die Logik pure bleibt.
protocol AccessibilityPermissionProviding {

    /// Liefert den aktuellen Status. Wird bei jedem Aufruf frisch gelesen,
    /// da macOS keinen Event-Callback für Permission-Changes bietet.
    func isGranted() -> Bool

    /// Zeigt macOS' System-Dialog „App will Bedienungshilfen nutzen".
    /// Non-blocking: kehrt sofort zurück, der Dialog-Klick erfolgt asynchron.
    func requestAccess()

    /// Öffnet Systemeinstellungen direkt auf der Accessibility-Seite.
    /// Über ein Deep-Link-Schema (`x-apple.systempreferences:`).
    func openSystemSettings()

    /// Öffnet den Finder und selektiert die Wipely.app. Hilft dem User,
    /// die App per „+"-Auswahl in die Bedienungshilfen-Liste zu ziehen —
    /// nötig unter App Sandbox, weil macOS sandboxed Apps nicht automatisch
    /// in der Liste registriert.
    func revealAppInFinder()
}


// MARK: - Produktions-Implementierung

struct SystemAccessibilityPermission: AccessibilityPermissionProviding {

    /// Env-Variable-Name für den Test-Hook.
    private static let simulateEnvKey = "WIPELY_SIMULATE_PERMISSION"

    func isGranted() -> Bool {
        #if DEBUG
        // Env-Override vor echtem AX-Call — erlaubt es, am Gerät
        // verschiedene Permission-States zu simulieren, ohne die echte
        // Systemeinstellung an/ab zu schalten. NUR in DEBUG aktiv, damit
        // im Release-Build niemand `export WIPELY_SIMULATE_PERMISSION=…`
        // setzen und den Permission-Check umgehen kann.
        if let simulated = ProcessInfo.processInfo.environment[Self.simulateEnvKey]?.lowercased() {
            return simulated == "granted"
        }
        #endif

        // AXIsProcessTrusted ist eine C-API aus ApplicationServices.
        // Liefert Bool, ob unser Prozess aktuell Accessibility-Access hat.
        return AXIsProcessTrusted()
    }

    func requestAccess() {
        // AXIsProcessTrustedWithOptions mit prompt=true zeigt den macOS-
        // System-Dialog „<App> möchte Bedienungshilfen nutzen". Der User
        // kann Ja/Nein klicken — das triggert das Erscheinen der App in
        // der Systemeinstellungs-Liste. Der Haken muss weiterhin manuell
        // gesetzt werden.
        //
        // C-Interop-Details: `kAXTrustedCheckOptionPrompt` ist eine
        // Core-Foundation-Konstante vom Typ Unmanaged<CFString>. Wir
        // packen sie in ein CFDictionary, die API-Argument-Konvention.
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [promptKey: true] as CFDictionary

        // Return-Value wird ignoriert — wir interessieren uns hier nur
        // für den Seiteneffekt (Dialog anzeigen, App registrieren).
        // Unterstrich `_` ist Swift's expliziter Discard für Return-Werte.
        _ = AXIsProcessTrustedWithOptions(options)
    }

    func openSystemSettings() {
        // Apple's dokumentiertes URL-Schema für Settings-Deep-Links.
        // Struktur: `x-apple.systempreferences:<bundle-id>?<anchor>`
        guard let url = URL(string:
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            WipelyLogger.auth.error("Deep-Link-URL für Accessibility-Settings konnte nicht gebaut werden")
            return
        }

        NSWorkspace.shared.open(url)
    }

    func revealAppInFinder() {
        // `Bundle.main.bundleURL` gibt die URL der laufenden Wipely.app zurück.
        // In Debug liegt sie im DerivedData (Xcode-Build-Output), im Release
        // im Programme-Ordner. Finder öffnet das Verzeichnis und selektiert
        // das Bundle — User kann's dann per Drag-and-Drop in die Bedienungs-
        // hilfen-Liste ziehen.
        let appURL = Bundle.main.bundleURL
        NSWorkspace.shared.activateFileViewerSelecting([appURL])
        WipelyLogger.auth.info("Revealed Wipely.app in Finder for permission registration")
    }
}
