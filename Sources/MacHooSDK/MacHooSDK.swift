import Foundation

/// Top-level metadata and version constants for `MacHooSDK`.
public enum MacHooSDK {
    /// Current semantic version of the SDK package.
    public static let version = "0.1.0"

    /// Default URL scheme used by `MacHooURLRoute` when no custom host scheme is provided.
    public static let defaultURLScheme = "machoo"

    /// Current wire protocol version supported by this release of the SDK.
    public static let protocolVersion: MacHooProtocolVersion = .current
}
