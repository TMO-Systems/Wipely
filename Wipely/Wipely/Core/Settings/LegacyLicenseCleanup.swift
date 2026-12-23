//
//  LegacyLicenseCleanup.swift
//  Wipely › Core › Settings
//
//  Bis Version 1.0 (Build 6) gab es eine optionale Premium-Freischaltung
//  per Lizenzschlüssel. Seit Build 7 sind alle Funktionen frei. Dieser
//  Helfer entfernt beim Start die Reste davon: den Schlüssel im macOS-
//  Schlüsselbund und die zwischengespeicherten Statuswerte.
//

import Foundation
import Security
import os


enum LegacyLicenseCleanup {

    static let keychainAccount = "license.key"

    static let userDefaultsKeys: [String] = [
        "de.jeskekox.Wipely.premium.isPremium",
        "de.jeskekox.Wipely.premium.purchasedTier",
        "de.jeskekox.Wipely.premium.lastValidatedAt",
    ]

    /// Idempotent: ohne Altdaten passiert nichts.
    static func run(
        defaults: UserDefaults = .standard,
        keychainService: String = Bundle.main.bundleIdentifier ?? "de.jeskekox.Wipely"
    ) {
        for key in userDefaultsKeys {
            defaults.removeObject(forKey: key)
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
        ]
        let status = SecItemDelete(query as CFDictionary)
        switch status {
        case errSecSuccess:
            WipelyLogger.app.notice("Alter Lizenzschlüssel aus dem Schlüsselbund entfernt")
        case errSecItemNotFound:
            break
        default:
            WipelyLogger.app.error(
                "Alter Lizenzschlüssel konnte nicht entfernt werden: OSStatus \(status, privacy: .public)"
            )
        }
    }
}
