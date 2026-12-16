import Foundation

/// Handshake payload sent by an out-of-process helper or CLI when connecting to a host.
public struct HandshakePayload: Sendable, Hashable, Codable {
    /// Reverse-DNS identifier of the external plugin.
    public let pluginID: String

    /// Human-readable client or helper name.
    public let clientName: String

    /// Semantic version of the external helper.
    public let clientVersion: String

    /// Permissions requested by the external helper.
    public let requestedPermissions: [PluginPermission]

    /// Creates a handshake payload.
    public init(
        pluginID: String,
        clientName: String,
        clientVersion: String,
        requestedPermissions: [PluginPermission] = [.ipc]
    ) {
        self.pluginID = pluginID
        self.clientName = clientName
        self.clientVersion = clientVersion
        self.requestedPermissions = requestedPermissions
    }
}

/// Wire payload instructing the host to publish or update a declarative notch activity.
public struct ActivityUpsertPayload: Sendable, Hashable, Codable {
    /// Plugin-local activity identifier.
    public let activityID: String

    /// Reverse-DNS identifier of the owning plugin.
    public let pluginID: String

    /// Display priority relative to competing activities.
    public let priority: NotchActivityPriority

    /// Visual chrome hint.
    public let style: NotchActivityStyle

    /// Activity lifecycle state.
    public let state: NotchActivityState

    /// Camera cutout safe-zone layout preference.
    public let cameraSafeLayout: CameraSafeLayout

    /// Declarative content rendered natively by the host.
    public let content: NotchContent

    /// Presentation tiers requested for this activity.
    public let supportedTiers: [NotchPresentationTier]

    /// Lightweight string metadata attached to the activity.
    public let metadata: [String: String]

    /// Creates an activity upsert wire payload.
    public init(
        activityID: String,
        pluginID: String,
        priority: NotchActivityPriority = .normal,
        style: NotchActivityStyle = .standard,
        state: NotchActivityState = .active,
        cameraSafeLayout: CameraSafeLayout = .automatic,
        content: NotchContent,
        supportedTiers: [NotchPresentationTier] = [.compact, .banner, .expanded],
        metadata: [String: String] = [:]
    ) {
        self.activityID = activityID
        self.pluginID = pluginID
        self.priority = priority
        self.style = style
        self.state = state
        self.cameraSafeLayout = cameraSafeLayout
        self.content = content
        self.supportedTiers = supportedTiers
        self.metadata = metadata
    }

    /// Creates an upsert payload from a declarative ``NotchActivity``.
    ///
    /// - Throws: ``MacHooError/invalidWirePayload(reason:)`` if `activity.content` is `nil`.
    public init(activity: NotchActivity) throws(MacHooError) {
        try activity.validate()
        guard let content = activity.content else {
            throw .invalidWirePayload(
                reason: "Activity '\(activity.id)' must provide declarative NotchContent for IPC transport."
            )
        }
        self.activityID = activity.id
        self.pluginID = activity.pluginID
        self.priority = activity.priority
        self.style = activity.style
        self.state = activity.state
        self.cameraSafeLayout = activity.cameraSafeLayout
        self.content = content
        self.supportedTiers = activity.supportedTiers.sorted { $0.rawValue < $1.rawValue }
        self.metadata = activity.metadata
    }

    /// Converts this wire payload into a validated ``NotchActivity`` descriptor.
    public func makeActivity(updatedAt: Date = Date()) throws(MacHooError) -> NotchActivity {
        let activity = NotchActivity(
            id: activityID,
            pluginID: pluginID,
            priority: priority,
            style: style,
            state: state,
            cameraSafeLayout: cameraSafeLayout,
            content: content,
            supportedTiers: Set(supportedTiers),
            metadata: metadata,
            updatedAt: updatedAt
        )
        try activity.validate()
        return activity
    }
}

/// Wire payload instructing the host to dismiss one or all activities for a plugin.
public struct ActivityDismissPayload: Sendable, Hashable, Codable {
    /// Reverse-DNS identifier of the owning plugin.
    public let pluginID: String

    /// Specific plugin-local activity ID to dismiss, or `nil` to dismiss all activities for `pluginID`.
    public let activityID: String?

    /// Creates a dismiss payload.
    public init(pluginID: String, activityID: String? = nil) {
        self.pluginID = pluginID
        self.activityID = activityID
    }
}

/// Wire payload representing an action invoked from the host or external client.
public struct PluginActionPayload: Sendable, Hashable, Codable {
    /// Target or originating plugin identifier.
    public let pluginID: String

    /// Action identifier.
    public let actionID: String

    /// Optional activity identifier associated with the action.
    public let activityID: String?

    /// Optional string key-value parameters.
    public let parameters: [String: String]

    /// Creates a plugin action wire payload.
    public init(
        pluginID: String,
        actionID: String,
        activityID: String? = nil,
        parameters: [String: String] = [:]
    ) {
        self.pluginID = pluginID
        self.actionID = actionID
        self.activityID = activityID
        self.parameters = parameters
    }

    /// Creates a wire payload from a ``PluginAction``.
    public init(action: PluginAction) {
        self.pluginID = action.pluginID
        self.actionID = action.actionID
        self.activityID = action.activityID
        self.parameters = action.parameters
    }

    /// Converts this wire payload into a ``PluginAction``.
    public func makeAction() -> PluginAction {
        PluginAction(
            pluginID: pluginID,
            actionID: actionID,
            activityID: activityID,
            parameters: parameters
        )
    }
}

/// Acknowledgement sent in response to a ``MacHooWireMessage``.
public struct WireAckPayload: Sendable, Hashable, Codable {
    /// Request identifier of the acknowledged message.
    public let inReplyTo: String

    /// `true` when the request was accepted and applied.
    public let accepted: Bool

    /// Optional human-readable status detail.
    public let message: String?

    /// Creates an acknowledgement payload.
    public init(inReplyTo: String, accepted: Bool = true, message: String? = nil) {
        self.inReplyTo = inReplyTo
        self.accepted = accepted
        self.message = message
    }
}

/// Machine-readable error codes emitted over the IPC wire protocol.
public enum WireErrorCode: String, CaseIterable, Sendable, Hashable, Codable {
    /// Client protocol version is incompatible with the host.
    case unsupportedVersion

    /// Wire payload failed schema or semantic validation.
    case invalidPayload

    /// Client is not authorized for the requested plugin identifier.
    case unauthorizedPlugin

    /// Target plugin or activity was not found.
    case notFound

    /// Unexpected host-side failure.
    case internalError
}

/// Error payload returned when a wire message cannot be processed.
public struct WireErrorPayload: Sendable, Hashable, Codable {
    /// Optional request identifier of the message that failed.
    public let inReplyTo: String?

    /// Machine-readable error category.
    public let code: WireErrorCode

    /// Human-readable error explanation.
    public let message: String

    /// Creates a wire error payload.
    public init(inReplyTo: String? = nil, code: WireErrorCode, message: String) {
        self.inReplyTo = inReplyTo
        self.code = code
        self.message = message
    }
}

/// Versioned, language-agnostic JSON envelope for out-of-process plugin IPC.
///
/// Designed for newline-delimited JSON (NDJSON) over local Unix domain sockets or stdio pipes,
/// using an explicit `"type"` discriminator and `"payload"` object so Swift, Rust, TypeScript,
/// and Python helpers can interoperate cleanly without `dlopen`.
public struct MacHooWireMessage: Sendable, Hashable {
    /// Tagged wire payload variants.
    public enum Payload: Sendable, Hashable {
        case handshake(HandshakePayload)
        case activityUpsert(ActivityUpsertPayload)
        case activityDismiss(ActivityDismissPayload)
        case pluginAction(PluginActionPayload)
        case ack(WireAckPayload)
        case error(WireErrorPayload)
    }

    /// Wire protocol version spoken by the sender.
    public let protocolVersion: MacHooProtocolVersion

    /// Unique correlation identifier for matching replies and acknowledgements.
    public let requestID: String

    /// Timestamp when the message was created.
    public let sentAt: Date

    /// Typed message payload.
    public let payload: Payload

    /// Creates a versioned wire message envelope.
    public init(
        protocolVersion: MacHooProtocolVersion = .current,
        requestID: String = UUID().uuidString,
        sentAt: Date = Date(),
        payload: Payload
    ) {
        self.protocolVersion = protocolVersion
        self.requestID = requestID
        self.sentAt = sentAt
        self.payload = payload
    }

    /// Validates the envelope correlation identifier and semantic invariants of ``payload``.
    public func validate() throws(MacHooError) {
        if requestID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw .invalidWirePayload(reason: "Wire message requestID must not be empty.")
        }

        switch payload {
        case .handshake(let handshake):
            try PluginManifest.validatePluginID(handshake.pluginID)
            if handshake.clientName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw .invalidWirePayload(reason: "Handshake clientName must not be empty.")
            }
            if !PluginManifest.isValidSemanticVersion(handshake.clientVersion) {
                throw .invalidWirePayload(
                    reason: "Handshake clientVersion '\(handshake.clientVersion)' must follow semantic versioning."
                )
            }
        case .activityUpsert(let upsert):
            _ = try upsert.makeActivity(updatedAt: sentAt)
        case .activityDismiss(let dismiss):
            try PluginManifest.validatePluginID(dismiss.pluginID)
            if let activityID = dismiss.activityID,
               activityID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw .invalidWirePayload(reason: "Dismiss activityID must not be empty when provided.")
            }
        case .pluginAction(let action):
            try PluginManifest.validatePluginID(action.pluginID)
            if action.actionID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw .invalidWirePayload(reason: "PluginAction actionID must not be empty.")
            }
        case .ack(let ack):
            if ack.inReplyTo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw .invalidWirePayload(reason: "Ack inReplyTo must not be empty.")
            }
        case .error(let error):
            if error.message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw .invalidWirePayload(reason: "Error message must not be empty.")
            }
        }
    }
}

extension MacHooWireMessage: Codable {
    private enum MessageType: String, Codable {
        case handshake
        case activityUpsert = "activity.upsert"
        case activityDismiss = "activity.dismiss"
        case pluginAction = "plugin.action"
        case ack
        case error
    }

    private enum CodingKeys: String, CodingKey {
        case protocolVersion
        case requestID
        case sentAt
        case type
        case payload
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.protocolVersion = try container.decode(MacHooProtocolVersion.self, forKey: .protocolVersion)
        self.requestID = try container.decode(String.self, forKey: .requestID)
        self.sentAt = try container.decode(Date.self, forKey: .sentAt)

        let type = try container.decode(MessageType.self, forKey: .type)
        switch type {
        case .handshake:
            self.payload = .handshake(try container.decode(HandshakePayload.self, forKey: .payload))
        case .activityUpsert:
            self.payload = .activityUpsert(try container.decode(ActivityUpsertPayload.self, forKey: .payload))
        case .activityDismiss:
            self.payload = .activityDismiss(try container.decode(ActivityDismissPayload.self, forKey: .payload))
        case .pluginAction:
            self.payload = .pluginAction(try container.decode(PluginActionPayload.self, forKey: .payload))
        case .ack:
            self.payload = .ack(try container.decode(WireAckPayload.self, forKey: .payload))
        case .error:
            self.payload = .error(try container.decode(WireErrorPayload.self, forKey: .payload))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(protocolVersion, forKey: .protocolVersion)
        try container.encode(requestID, forKey: .requestID)
        try container.encode(sentAt, forKey: .sentAt)

        switch payload {
        case .handshake(let value):
            try container.encode(MessageType.handshake, forKey: .type)
            try container.encode(value, forKey: .payload)
        case .activityUpsert(let value):
            try container.encode(MessageType.activityUpsert, forKey: .type)
            try container.encode(value, forKey: .payload)
        case .activityDismiss(let value):
            try container.encode(MessageType.activityDismiss, forKey: .type)
            try container.encode(value, forKey: .payload)
        case .pluginAction(let value):
            try container.encode(MessageType.pluginAction, forKey: .type)
            try container.encode(value, forKey: .payload)
        case .ack(let value):
            try container.encode(MessageType.ack, forKey: .type)
            try container.encode(value, forKey: .payload)
        case .error(let value):
            try container.encode(MessageType.error, forKey: .type)
            try container.encode(value, forKey: .payload)
        }
    }
}

/// JSON and NDJSON encoder/decoder for ``MacHooWireMessage`` with protocol version validation.
public struct MacHooWireCodec: Sendable {
    /// Host protocol version enforced when decoding messages.
    public let hostVersion: MacHooProtocolVersion

    /// Creates a codec enforcing compatibility against `hostVersion`.
    public init(hostVersion: MacHooProtocolVersion = .current) {
        self.hostVersion = hostVersion
    }

    /// Encodes a wire message as UTF-8 JSON with ISO 8601 dates.
    public func encode(
        _ message: MacHooWireMessage,
        prettyPrinted: Bool = false
    ) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if prettyPrinted {
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        } else {
            encoder.outputFormatting = [.sortedKeys]
        }
        return try encoder.encode(message)
    }

    /// Encodes a wire message as a single newline-terminated JSON line (NDJSON) for stream transports.
    public func encodeLine(_ message: MacHooWireMessage) throws -> Data {
        var data = try encode(message, prettyPrinted: false)
        data.append(0x0A)
        return data
    }

    /// Decodes a UTF-8 JSON or NDJSON message and validates protocol version compatibility.
    ///
    /// - Throws: ``MacHooError/unsupportedProtocolVersion(received:supported:)`` when
    ///   `validateVersion` is `true` and the message version is incompatible with ``hostVersion``.
    public func decode(
        _ data: Data,
        validateVersion: Bool = true
    ) throws -> MacHooWireMessage {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let message: MacHooWireMessage
        do {
            message = try decoder.decode(MacHooWireMessage.self, from: data)
        } catch {
            throw MacHooError.invalidWirePayload(reason: error.localizedDescription)
        }

        if validateVersion && !message.protocolVersion.isCompatible(with: hostVersion) {
            throw MacHooError.unsupportedProtocolVersion(
                received: message.protocolVersion,
                supported: hostVersion
            )
        }

        return message
    }
}

/// Safe URL route builder and parser for lightweight plugin actions and activity dismissal.
///
/// Format:
/// - Action: `<scheme>://plugin/<pluginID>/action/<actionID>?activity=<id>&param=value`
/// - Dismiss: `<scheme>://plugin/<pluginID>/dismiss?activity=<id>`
public enum MacHooURLRoute: Sendable, Hashable {
    /// Triggers a plugin action via URL routing.
    case action(PluginAction)

    /// Dismisses one or all activities owned by a plugin.
    case dismiss(ActivityDismissPayload)

    /// Encodes this route as a URL using `scheme` (defaults to ``MacHooSDK/defaultURLScheme``).
    public func makeURL(scheme: String = MacHooSDK.defaultURLScheme) throws(MacHooError) -> URL {
        var components = URLComponents()
        components.scheme = scheme
        components.host = "plugin"

        switch self {
        case .action(let action):
            try PluginManifest.validatePluginID(action.pluginID)
            guard !action.actionID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw .invalidWirePayload(reason: "Action ID must not be empty in URL route.")
            }
            components.path = "/\(action.pluginID)/action/\(action.actionID)"
            var items: [URLQueryItem] = []
            if let activityID = action.activityID {
                items.append(URLQueryItem(name: "activity", value: activityID))
            }
            for key in action.parameters.keys.sorted() {
                if key == "activity" {
                    throw .invalidWirePayload(
                        reason: "Parameter key 'activity' is reserved for activityID in URL routes."
                    )
                }
                items.append(URLQueryItem(name: key, value: action.parameters[key]))
            }
            components.queryItems = items.isEmpty ? nil : items

        case .dismiss(let payload):
            try PluginManifest.validatePluginID(payload.pluginID)
            components.path = "/\(payload.pluginID)/dismiss"
            if let activityID = payload.activityID {
                components.queryItems = [URLQueryItem(name: "activity", value: activityID)]
            }
        }

        guard let url = components.url else {
            throw .invalidWirePayload(reason: "Could not assemble URL route.")
        }
        return url
    }

    /// Parses a plugin URL route, optionally verifying that its scheme matches `expectedScheme`.
    public static func parse(
        _ url: URL,
        expectedScheme: String? = MacHooSDK.defaultURLScheme
    ) throws(MacHooError) -> MacHooURLRoute {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            throw .invalidWirePayload(reason: "Malformed URL.")
        }

        if let expectedScheme, components.scheme?.lowercased() != expectedScheme.lowercased() {
            throw .invalidWirePayload(
                reason: "Expected URL scheme '\(expectedScheme)', got '\(components.scheme ?? "nil")'."
            )
        }

        guard components.host == "plugin" else {
            throw .invalidWirePayload(reason: "Expected URL host 'plugin'.")
        }

        let segments = components.path.split(separator: "/").map(String.init)
        guard segments.count >= 2 else {
            throw .invalidWirePayload(reason: "URL path must specify a plugin ID and route verb.")
        }

        let pluginID = segments[0]
        try PluginManifest.validatePluginID(pluginID)

        let queryItems = components.queryItems ?? []
        switch segments[1] {
        case "action":
            guard segments.count == 3, !segments[2].isEmpty else {
                throw .invalidWirePayload(reason: "Action URL route must include an action identifier.")
            }
            var activityID: String?
            var parameters: [String: String] = [:]
            for item in queryItems {
                guard let value = item.value else { continue }
                if item.name == "activity" {
                    activityID = value
                } else {
                    parameters[item.name] = value
                }
            }
            return .action(
                PluginAction(
                    pluginID: pluginID,
                    actionID: segments[2],
                    activityID: activityID,
                    parameters: parameters
                )
            )

        case "dismiss":
            guard segments.count == 2 else {
                throw .invalidWirePayload(reason: "Dismiss URL route does not accept extra path segments.")
            }
            let activityID = queryItems.first { $0.name == "activity" }?.value
            return .dismiss(ActivityDismissPayload(pluginID: pluginID, activityID: activityID))

        default:
            throw .invalidWirePayload(reason: "Unknown plugin URL route verb '\(segments[1])'.")
        }
    }
}
