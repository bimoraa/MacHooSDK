import Foundation

/// Static metadata describing a `MacHooPlugin`.
///
/// Hosts validate every manifest before registration to guarantee well-formed reverse-DNS
/// identifiers, semantic version strings, and non-empty display metadata.
public struct PluginManifest: Sendable, Hashable, Codable, Identifiable {
    /// Reverse-DNS plugin identifier (for example, `"com.example.pomodoro"`).
    public let id: String

    /// Human-readable display name shown in the host catalog and Settings.
    public let name: String

    /// Semantic version string (`MAJOR.MINOR.PATCH`, with optional prerelease suffix).
    public let version: String

    /// Concise one-line description of what the plugin does.
    public let summary: String

    /// Optional author or organization name.
    public let author: String?

    /// Optional project homepage or repository URL.
    public let homepageURL: URL?

    /// Category used to group the plugin in host catalogs and Settings.
    public let category: PluginCategory

    /// SF Symbol name representing the plugin when no custom app icon is provided.
    public let symbolName: String

    /// Minimum `MacHooSDK` semantic version required by this plugin.
    public let minimumSDKVersion: String

    /// Permissions declared by the plugin for transparent user disclosure.
    public let requiredPermissions: Set<PluginPermission>

    /// Search keywords improving discoverability in host catalogs.
    public let keywords: [String]

    /// Creates a plugin manifest.
    public init(
        id: String,
        name: String,
        version: String,
        summary: String,
        author: String? = nil,
        homepageURL: URL? = nil,
        category: PluginCategory = .utilities,
        symbolName: String? = nil,
        minimumSDKVersion: String = MacHooSDK.version,
        requiredPermissions: Set<PluginPermission> = [],
        keywords: [String] = []
    ) {
        self.id = id
        self.name = name
        self.version = version
        self.summary = summary
        self.author = author
        self.homepageURL = homepageURL
        self.category = category
        self.symbolName = symbolName ?? category.defaultSymbolName
        self.minimumSDKVersion = minimumSDKVersion
        self.requiredPermissions = requiredPermissions
        self.keywords = keywords
    }

    /// Validates the manifest fields according to `MacHooSDK` conventions.
    ///
    /// - Throws: ``MacHooError/invalidManifest(reason:)`` if the identifier, display name,
    ///   version, or minimum SDK version is malformed.
    public func validate() throws(MacHooError) {
        try Self.validatePluginID(id)

        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw .invalidManifest(reason: "Plugin name must not be empty.")
        }

        if summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw .invalidManifest(reason: "Plugin summary must not be empty.")
        }

        if symbolName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw .invalidManifest(reason: "Symbol name must not be empty.")
        }

        if !Self.isValidSemanticVersion(version) {
            throw .invalidManifest(
                reason: "Version '\(version)' must follow semantic versioning (e.g. '1.0.0')."
            )
        }

        if !Self.isValidSemanticVersion(minimumSDKVersion) {
            throw .invalidManifest(
                reason: "Minimum SDK version '\(minimumSDKVersion)' must follow semantic versioning."
            )
        }
    }

    /// Returns `true` when `query` is empty or matches the manifest's name, summary,
    /// category, identifier, or keywords.
    public func matches(searchQuery query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        let searchable = [
            id,
            name,
            summary,
            category.displayName,
            author ?? "",
            keywords.joined(separator: " "),
        ].joined(separator: " ")
        return searchable.localizedStandardContains(trimmed)
    }

    /// Validates a reverse-DNS plugin identifier.
    public static func validatePluginID(_ id: String) throws(MacHooError) {
        guard !id.isEmpty, id.count <= 128 else {
            throw .invalidManifest(
                reason: "Plugin ID must be between 1 and 128 characters."
            )
        }

        let segments = id.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count >= 2 else {
            throw .invalidManifest(
                reason: "Plugin ID '\(id)' must use reverse-DNS format with at least two dot-separated segments (e.g. 'com.example.plugin')."
            )
        }

        for segment in segments {
            guard !segment.isEmpty else {
                throw .invalidManifest(
                    reason: "Plugin ID '\(id)' must not contain empty segments or leading/trailing dots."
                )
            }
            guard let first = segment.first, first.isASCIILowercaseAlphanumeric else {
                throw .invalidManifest(
                    reason: "Each segment of plugin ID '\(id)' must start with a lowercase ASCII letter or digit."
                )
            }
            guard segment.allSatisfy({ $0.isASCIILowercaseAlphanumeric || $0 == "-" }) else {
                throw .invalidManifest(
                    reason: "Plugin ID '\(id)' may contain only lowercase ASCII letters, digits, hyphens, and dots."
                )
            }
            guard segment.last != "-" else {
                throw .invalidManifest(
                    reason: "Segments in plugin ID '\(id)' must not end with a hyphen."
                )
            }
        }
    }

    static func isValidSemanticVersion(_ string: String) -> Bool {
        let coreAndBuild = string.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false)
        guard !coreAndBuild.isEmpty else { return false }
        if coreAndBuild.count == 2 {
            let build = coreAndBuild[1]
            guard !build.isEmpty, build.allSatisfy(\.isASCIISemVerExtensionChar) else { return false }
        }

        let coreAndPrerelease = coreAndBuild[0].split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        if coreAndPrerelease.count == 2 {
            let prerelease = coreAndPrerelease[1]
            guard !prerelease.isEmpty, prerelease.allSatisfy(\.isASCIISemVerExtensionChar) else { return false }
        }

        let parts = coreAndPrerelease[0].split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return false }

        for part in parts {
            guard !part.isEmpty, part.allSatisfy(\.isASCIIDigit) else { return false }
            if part.count > 1 && part.first == "0" { return false }
        }

        return true
    }
}

private extension Character {
    var isASCIIDigit: Bool {
        guard let scalar = unicodeScalars.first, unicodeScalars.count == 1 else { return false }
        return scalar.value >= 48 && scalar.value <= 57
    }

    var isASCIILowercaseAlphanumeric: Bool {
        guard let scalar = unicodeScalars.first, unicodeScalars.count == 1 else { return false }
        let value = scalar.value
        return (value >= 97 && value <= 122) || (value >= 48 && value <= 57)
    }

    var isASCIISemVerExtensionChar: Bool {
        guard let scalar = unicodeScalars.first, unicodeScalars.count == 1 else { return false }
        let value = scalar.value
        return (value >= 48 && value <= 57)
            || (value >= 65 && value <= 90)
            || (value >= 97 && value <= 122)
            || value == 45
            || value == 46
    }
}
