import Foundation
import MacHooSDK
import Testing

private struct UserPreferencePayload: Codable, Equatable, Sendable {
    let focusMinutes: Int
    let soundEnabled: Bool
    let tags: [String]
}

@Suite("PluginStorage Isolation & Typed Persistence")
struct PluginStorageTests {
    @Test("InMemoryPluginStorage encodes primitives and Codable structs while isolating sibling plugins")
    func inMemoryStorageIsolation() throws {
        let vault = InMemoryStorageVault()
        let alpha = vault.storage(for: "com.example.alpha")
        let beta = vault.storage(for: "com.example.beta")

        try alpha.set(true, forKey: "enabled")
        try alpha.set(42, forKey: "count")
        try alpha.set(3.5, forKey: "ratio")
        try alpha.set("focus", forKey: "label")
        let pref = UserPreferencePayload(focusMinutes: 30, soundEnabled: true, tags: ["deep", "work"])
        try alpha.set(pref, forKey: "pref")

        try beta.set("beta-only", forKey: "label")

        #expect(try alpha.value(forKey: "enabled", as: Bool.self) == true)
        #expect(try alpha.value(forKey: "count", as: Int.self) == 42)
        #expect(try alpha.value(forKey: "ratio", as: Double.self) == 3.5)
        #expect(try alpha.value(forKey: "label", as: String.self) == "focus")
        #expect(try alpha.value(forKey: "pref", as: UserPreferencePayload.self) == pref)
        #expect(try alpha.value(forKey: "missing", default: 99) == 99)

        // Sibling plugin sees only its own namespace.
        #expect(try beta.value(forKey: "label", as: String.self) == "beta-only")
        #expect(try beta.value(forKey: "count", as: Int.self) == nil)
        #expect(beta.allKeys() == ["label"])

        // Clearing alpha leaves beta intact.
        alpha.removeAll()
        #expect(alpha.allKeys().isEmpty)
        #expect(try beta.value(forKey: "label", as: String.self) == "beta-only")
    }

    @Test("UserDefaultsPluginStorage enforces strict key prefixes and leaves unrelated keys untouched")
    func userDefaultsStorageIsolation() throws {
        let suiteName = "dev.machoo.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set("host-value", forKey: "host.global.setting")

        let alpha = UserDefaultsPluginStorage(pluginID: "com.example.alpha", suiteName: suiteName)
        let beta = UserDefaultsPluginStorage(pluginID: "com.example.beta", suiteName: suiteName)

        try alpha.set(15, forKey: "minutes")
        try beta.set(45, forKey: "minutes")

        #expect(try alpha.value(forKey: "minutes", as: Int.self) == 15)
        #expect(try beta.value(forKey: "minutes", as: Int.self) == 45)
        #expect(alpha.allKeys() == ["minutes"])
        #expect(beta.allKeys() == ["minutes"])

        alpha.removeAll()
        #expect(alpha.allKeys().isEmpty)
        #expect(try beta.value(forKey: "minutes", as: Int.self) == 45)
        #expect(defaults.string(forKey: "host.global.setting") == "host-value")
    }

    @Test("Invalid storage keys and corrupt payloads throw typed MacHooError")
    func storageErrorHandling() throws {
        let storage = InMemoryPluginStorage(pluginID: "com.example.errors")

        #expect(throws: MacHooError.invalidStorageKey("  ")) {
            try storage.set("value", forKey: "  ")
        }

        try storage.setData(Data("not-json".utf8), forKey: "corrupt")
        #expect(throws: MacHooError.self) {
            _ = try storage.value(forKey: "corrupt", as: Int.self)
        }
    }
}
