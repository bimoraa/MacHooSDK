import Foundation

/// Action routed between the host surface (notch buttons, command palette, shortcuts, IPC) and a plugin.
public struct PluginAction: Sendable, Hashable, Codable {

    /// Reverse-DNS identifier of the target or originating plugin.
    public let pluginID: String

    /// Action or command identifier (for example, `"start"`, `"pause"`, or `"reset"`).
    public let actionID: String

    /// Optional plugin-local activity identifier when triggered from a specific notch activity.
    public let activityID: String?

    /// Optional string key-value arguments accompanying the action.
    public let parameters: [String: String]

    /// Creates a plugin action.
    public init(
        pluginID: String,
        actionID: String,
        activityID: String? = nil,
        parameters: [String: String] = [:]
    ) {

        self.pluginID   = pluginID
        self.actionID   = actionID
        self.activityID = activityID
        self.parameters = parameters

    }

}

/// Host capability surface provided to an active `MacHooPlugin`.
///
/// Each plugin receives a context scoped to its own `pluginID`, enforcing storage isolation and
/// preventing plugins from mutating activities owned by another plugin.
@MainActor
public protocol MacHooHostContext: AnyObject {

    /// Identifier of the plugin bound to this context.
    var pluginID: String { get }

    /// Current display surface, camera cutout, motion preference, and appearance metadata.
    var environment: HostEnvironmentInfo { get }

    /// Scoped key-value storage isolated to this plugin's namespace.
    var storage: any PluginStorage { get }

    /// Publishes a new activity or replaces an existing activity with the same `id` for this plugin.
    ///
    /// Passing an activity with `state == .dismissed` removes it if present.
    func publish(_ activity: NotchActivity) throws

    /// Updates an existing published activity, throwing `MacHooError.activityNotFound` if absent.
    func update(_ activity: NotchActivity) throws

    /// Dismisses a single activity published by this plugin.
    func dismissActivity(id activityID: String)

    /// Dismisses every active activity published by this plugin.
    func dismissAllActivities()

    /// Dispatches an outbound action from the plugin to the host.
    func dispatch(_ action: PluginAction) async throws

    /// Returns all activities currently published by this plugin, ordered by priority.
    func activeActivities() -> [NotchActivity]

}
