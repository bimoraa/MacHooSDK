import Foundation

/// Top-level version and URL scheme constants for `MacHooSDK`.
public enum MacHooSDK {

    /// Current semantic version of the SDK package.
    public static let version = "0.1.0"

    /// Default URL scheme used by `MacHooURLRoute` when no host scheme is specified.
    public static let defaultURLScheme = "machoo"

    /// Current wire protocol version spoken by this SDK release.
    public static let protocolVersion: MacHooProtocolVersion = .current

}
