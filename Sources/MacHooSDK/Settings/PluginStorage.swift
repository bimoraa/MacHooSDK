import Foundation

/// Scoped key-value persistence dedicated to a single plugin namespace.
///
/// Plugins interact exclusively with their assigned ``PluginStorage`` instance rather than
/// raw global `UserDefaults`, guaranteeing isolation between plugins and clean teardown.
public protocol PluginStorage: Sendable {
    /// Reverse-DNS identifier of the plugin that owns this namespace.
    var pluginID: String { get }

    /// Returns the raw encoded bytes stored under `key`, or `nil` if absent.
    func data(forKey key: String) -> Data?

    /// Writes raw bytes under `key`, or deletes the entry when `data` is `nil`.
    func setData(_ data: Data?, forKey key: String) throws

    /// Removes the value stored under `key`.
    func removeValue(forKey key: String)

    /// Returns all keys currently stored inside this plugin's namespace.
    func allKeys() -> Set<String>

    /// Removes all stored values belonging exclusively to this plugin.
    func removeAll()
}

public extension PluginStorage {
    /// Returns `true` if a value is currently stored under `key`.
    func contains(key: String) -> Bool {
        data(forKey: key) != nil
    }

    /// Encodes and stores any `Encodable` value (including primitives and custom structs) under `key`.
    func set<Value: Encodable>(_ value: Value, forKey key: String) throws {
        try validateStorageKey(key)
        do {
            let encoded = try JSONEncoder().encode(value)
            try setData(encoded, forKey: key)
        } catch let error as MacHooError {
            throw error
        } catch {
            throw MacHooError.storageCodingFailed(
                key: key,
                underlyingDescription: error.localizedDescription
            )
        }
    }

    /// Decodes a previously stored `Decodable` value under `key`, or returns `nil` if absent.
    func value<Value: Decodable>(
        forKey key: String,
        as type: Value.Type = Value.self
    ) throws -> Value? {
        try validateStorageKey(key)
        guard let raw = data(forKey: key) else { return nil }
        do {
            return try JSONDecoder().decode(Value.self, from: raw)
        } catch {
            throw MacHooError.storageCodingFailed(
                key: key,
                underlyingDescription: error.localizedDescription
            )
        }
    }

    /// Decodes a stored value under `key`, falling back to `defaultValue` when the key is unset.
    func value<Value: Decodable>(
        forKey key: String,
        default defaultValue: Value
    ) throws -> Value {
        try value(forKey: key, as: Value.self) ?? defaultValue
    }
}

func validateStorageKey(_ key: String) throws(MacHooError) {
    if key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        throw .invalidStorageKey(key)
    }
}

/// Thread-safe in-memory storage backing partitioned cleanly by `pluginID`.
///
/// Useful for hosts running ephemeral sessions and for unit tests verifying storage isolation
/// across multiple plugins sharing one backing vault.
public final class InMemoryStorageVault: @unchecked Sendable {
    private let lock = NSLock()
    private var namespaces: [String: [String: Data]] = [:]

    /// Creates an empty in-memory vault.
    public init() {}

    /// Returns a ``PluginStorage`` handle isolated to `pluginID`.
    public func storage(for pluginID: String) -> InMemoryPluginStorage {
        InMemoryPluginStorage(pluginID: pluginID, vault: self)
    }

    fileprivate func data(pluginID: String, key: String) -> Data? {
        lock.withLock {
            namespaces[pluginID]?[key]
        }
    }

    fileprivate func setData(_ data: Data?, pluginID: String, key: String) {
        lock.withLock {
            if let data {
                namespaces[pluginID, default: [:]][key] = data
            } else {
                namespaces[pluginID]?.removeValue(forKey: key)
            }
        }
    }

    fileprivate func removeValue(pluginID: String, key: String) {
        lock.withLock {
            _ = namespaces[pluginID]?.removeValue(forKey: key)
        }
    }

    fileprivate func allKeys(pluginID: String) -> Set<String> {
        lock.withLock {
            Set(namespaces[pluginID]?.keys ?? [:].keys)
        }
    }

    fileprivate func removeAll(pluginID: String) {
        lock.withLock {
            _ = namespaces.removeValue(forKey: pluginID)
        }
    }
}

/// In-memory ``PluginStorage`` scoped to a single plugin namespace.
public final class InMemoryPluginStorage: PluginStorage, Sendable {
    public let pluginID: String
    private let vault: InMemoryStorageVault

    /// Creates an in-memory storage namespace for `pluginID`.
    public init(pluginID: String, vault: InMemoryStorageVault = InMemoryStorageVault()) {
        self.pluginID = pluginID
        self.vault = vault
    }

    public func data(forKey key: String) -> Data? {
        vault.data(pluginID: pluginID, key: key)
    }

    public func setData(_ data: Data?, forKey key: String) throws {
        try validateStorageKey(key)
        vault.setData(data, pluginID: pluginID, key: key)
    }

    public func removeValue(forKey key: String) {
        vault.removeValue(pluginID: pluginID, key: key)
    }

    public func allKeys() -> Set<String> {
        vault.allKeys(pluginID: pluginID)
    }

    public func removeAll() {
        vault.removeAll(pluginID: pluginID)
    }
}

/// `UserDefaults`-backed ``PluginStorage`` enforcing a strict per-plugin key prefix.
///
/// Every key is stored under `"dev.machoo.plugin.<pluginID>.<key>"`, preventing plugins from
/// reading or mutating unrelated host or sibling plugin preferences.
public final class UserDefaultsPluginStorage: PluginStorage, @unchecked Sendable {
    public let pluginID: String

    private let suiteName: String?
    private let keyPrefix: String
    private let lock = NSLock()

    /// Creates a `UserDefaults`-backed scoped storage namespace.
    ///
    /// - Parameters:
    ///   - pluginID: Reverse-DNS identifier owning this namespace.
    ///   - suiteName: Optional `UserDefaults` suite name. Pass `nil` to use `UserDefaults.standard`.
    ///   - namespacePrefix: Prefix prepended before `pluginID` (defaults to `"dev.machoo.plugin"`).
    public init(
        pluginID: String,
        suiteName: String? = nil,
        namespacePrefix: String = "dev.machoo.plugin"
    ) {
        self.pluginID = pluginID
        self.suiteName = suiteName
        self.keyPrefix = "\(namespacePrefix).\(pluginID)."
    }

    private func resolveDefaults() -> UserDefaults {
        if let suiteName, let suite = UserDefaults(suiteName: suiteName) {
            return suite
        }
        return .standard
    }

    private func namespacedKey(_ key: String) -> String {
        "\(keyPrefix)\(key)"
    }

    public func data(forKey key: String) -> Data? {
        lock.withLock {
            resolveDefaults().data(forKey: namespacedKey(key))
        }
    }

    public func setData(_ data: Data?, forKey key: String) throws {
        try validateStorageKey(key)
        lock.withLock {
            let defaults = resolveDefaults()
            let fullKey = namespacedKey(key)
            if let data {
                defaults.set(data, forKey: fullKey)
            } else {
                defaults.removeObject(forKey: fullKey)
            }
        }
    }

    public func removeValue(forKey key: String) {
        lock.withLock {
            resolveDefaults().removeObject(forKey: namespacedKey(key))
        }
    }

    public func allKeys() -> Set<String> {
        lock.withLock {
            let representation = resolveDefaults().dictionaryRepresentation()
            var result = Set<String>()
            for key in representation.keys where key.hasPrefix(keyPrefix) {
                result.insert(String(key.dropFirst(keyPrefix.count)))
            }
            return result
        }
    }

    public func removeAll() {
        lock.withLock {
            let defaults = resolveDefaults()
            let representation = defaults.dictionaryRepresentation()
            for key in representation.keys where key.hasPrefix(keyPrefix) {
                defaults.removeObject(forKey: key)
            }
        }
    }
}
