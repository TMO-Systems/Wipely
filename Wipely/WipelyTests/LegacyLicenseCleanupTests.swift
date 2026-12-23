//
//  LegacyLicenseCleanupTests.swift
//  WipelyTests
//

import Testing
import Foundation
import Security
@testable import Wipely


@Suite("LegacyLicenseCleanup — Altdaten entfernen")
@MainActor
struct LegacyLicenseCleanupTests {

    private func query(service: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: LegacyLicenseCleanup.keychainAccount,
        ]
    }

    @Test("Entfernt Schlüsselbund-Eintrag und alte Statuswerte, lässt andere Werte stehen")
    func removesLegacyData() throws {
        let id = "LegacyLicenseCleanupTests-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: id))
        defer { defaults.removePersistentDomain(forName: id) }
        for key in LegacyLicenseCleanup.userDefaultsKeys {
            defaults.set("alt", forKey: key)
        }
        defaults.set("bleibt", forKey: "anderer.key")

        var item = query(service: id)
        item[kSecValueData as String] = Data("TEST".utf8)
        #expect(SecItemAdd(item as CFDictionary, nil) == errSecSuccess)

        LegacyLicenseCleanup.run(defaults: defaults, keychainService: id)

        for key in LegacyLicenseCleanup.userDefaultsKeys {
            #expect(defaults.object(forKey: key) == nil)
        }
        #expect(defaults.string(forKey: "anderer.key") == "bleibt")
        #expect(SecItemCopyMatching(query(service: id) as CFDictionary, nil) == errSecItemNotFound)
    }

    @Test("Läuft ohne Altdaten folgenlos durch")
    func isIdempotent() throws {
        let id = "LegacyLicenseCleanupTests-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: id))
        LegacyLicenseCleanup.run(defaults: defaults, keychainService: id)
        LegacyLicenseCleanup.run(defaults: defaults, keychainService: id)
        #expect(SecItemCopyMatching(query(service: id) as CFDictionary, nil) == errSecItemNotFound)
    }
}
