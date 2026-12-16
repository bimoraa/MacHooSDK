import Foundation

/// Semantic version of the `MacHooSDK` out-of-process IPC wire protocol.
///
/// Encodes and decodes as a plain `"MAJOR.MINOR.PATCH"` JSON string so external clients
/// written in Swift, Rust, TypeScript, Python, or shell scripts can negotiate compatibility cleanly.
public struct MacHooProtocolVersion: Sendable, Hashable, Comparable, CustomStringConvertible {
    /// Major protocol version. Incompatible breaking changes increment `major`.
    public let major: Int

    /// Minor protocol version. Backwards-compatible additions increment `minor`.
    public let minor: Int

    /// Patch protocol version. Documentation or non-breaking clarifications increment `patch`.
    public let patch: Int

    /// Current wire protocol version spoken by this release of `MacHooSDK`.
    public static let current = MacHooProtocolVersion(major: 1, minor: 0, patch: 0)

    /// Creates a protocol version from numeric components.
    public init(major: Int, minor: Int, patch: Int) {
        self.major = max(0, major)
        self.minor = max(0, minor)
        self.patch = max(0, patch)
    }

    /// Parses a `"MAJOR.MINOR.PATCH"` version string, returning `nil` if malformed.
    public init?(_ string: String) {
        let parts = string.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }

        var numbers: [Int] = []
        numbers.reserveCapacity(3)

        for part in parts {
            guard !part.isEmpty else { return nil }
            if part.count > 1 && part.first == "0" { return nil }
            guard let value = Int(part), value >= 0 else { return nil }
            guard part.unicodeScalars.allSatisfy({ $0.value >= 48 && $0.value <= 57 }) else {
                return nil
            }
            numbers.append(value)
        }

        self.major = numbers[0]
        self.minor = numbers[1]
        self.patch = numbers[2]
    }

    public var description: String {
        "\(major).\(minor).\(patch)"
    }

    /// Returns `true` when this client/message version can be safely processed by `hostVersion`.
    ///
    /// Compatibility requires an identical `major` version and a `minor` version no newer
    /// than the host's supported `minor` version.
    public func isCompatible(with hostVersion: MacHooProtocolVersion = .current) -> Bool {
        major == hostVersion.major && minor <= hostVersion.minor
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }
}

extension MacHooProtocolVersion: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        guard let parsed = MacHooProtocolVersion(raw) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid MacHooProtocolVersion string '\(raw)'."
            )
        }
        self = parsed
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}
