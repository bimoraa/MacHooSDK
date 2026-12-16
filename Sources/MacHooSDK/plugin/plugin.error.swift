import Foundation

/// Errors thrown during manifest validation, plugin lifecycle management, activity publishing,
/// scoped storage access, or wire protocol decoding.
public enum MacHooError: Error, Sendable, Hashable, LocalizedError {

    /// The plugin manifest failed validation.
    case invalidManifest(reason: String)

    /// A plugin with the same identifier is already registered.
    case duplicatePluginID(String)

    /// No registered plugin matches the requested identifier.
    case pluginNotFound(String)

    /// The operation requires an active plugin, but the target plugin is disabled or failed.
    case pluginNotActive(String)

    /// The activity descriptor failed validation.
    case invalidActivity(reason: String)

    /// A plugin attempted to mutate an activity owned by another plugin.
    case pluginIDMismatch(expected: String, actual: String)

    /// No active activity with the specified identifier exists for the plugin.
    case activityNotFound(pluginID: String, activityID: String)

    /// A storage key was empty or whitespace-only.
    case invalidStorageKey(String)

    /// Encoding or decoding a persisted storage value failed.
    case storageCodingFailed(key: String, underlyingDescription: String)

    /// An incoming wire message declared a protocol version incompatible with the host.
    case unsupportedProtocolVersion(received: MacHooProtocolVersion, supported: MacHooProtocolVersion)

    /// An IPC payload or URL route could not be decoded or validated.
    case invalidWirePayload(reason: String)

    public var errorDescription: String? {

        switch self {
        case .invalidManifest(let reason):
            return "Invalid plugin manifest: \(reason)"
        case .duplicatePluginID(let id):
            return "A plugin with identifier '\(id)' is already registered."
        case .pluginNotFound(let id):
            return "No plugin registered with identifier '\(id)'."
        case .pluginNotActive(let id):
            return "Plugin '\(id)' is not currently active."
        case .invalidActivity(let reason):
            return "Invalid notch activity: \(reason)"
        case .pluginIDMismatch(let expected, let actual):
            return "Activity plugin ID '\(actual)' does not match owning plugin '\(expected)'."
        case .activityNotFound(let pluginID, let activityID):
            return "Activity '\(activityID)' was not found for plugin '\(pluginID)'."
        case .invalidStorageKey(let key):
            return "Invalid storage key '\(key)'."
        case .storageCodingFailed(let key, let underlyingDescription):
            return "Failed to encode or decode value for key '\(key)': \(underlyingDescription)"
        case .unsupportedProtocolVersion(let received, let supported):
            return "Unsupported wire protocol version \(received); host supports \(supported)."
        case .invalidWirePayload(let reason):
            return "Invalid wire payload: \(reason)"
        }

    }

}
