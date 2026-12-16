import Foundation
import Observation

/// Current lifecycle status of a plugin registered in ``MacHooRegistry``.
public enum PluginLifecycleState: String, CaseIterable, Sendable, Hashable, Codable {
    /// Registered and validated, but currently disabled.
    case registered

    /// Enabled and activated via `MacHooPlugin.activate(in:)`.
    case active

    /// Activation threw an error; any partially published activities were rolled back.
    case failed
}

/// Immutable summary snapshot of a registered plugin exposed by ``MacHooRegistry``.
public struct RegisteredPluginInfo: Sendable, Hashable, Identifiable {
    /// Validated plugin manifest.
    public let manifest: PluginManifest

    /// Current lifecycle state in the registry.
    public let state: PluginLifecycleState

    /// Commands exposed by the plugin.
    public let commands: [PluginCommand]

    /// Shortcuts offered by the plugin.
    public let shortcuts: [ShortcutDescriptor]

    /// Whether the plugin supplies a Settings page.
    public let hasSettingsPage: Bool

    public var id: String { manifest.id }

    /// Creates a plugin info snapshot.
    public init(
        manifest: PluginManifest,
        state: PluginLifecycleState,
        commands: [PluginCommand],
        shortcuts: [ShortcutDescriptor],
        hasSettingsPage: Bool
    ) {
        self.manifest = manifest
        self.state = state
        self.commands = commands
        self.shortcuts = shortcuts
        self.hasSettingsPage = hasSettingsPage
    }
}

/// Host-side registry that manages plugin validation, lifecycle transitions, scoped contexts,
/// activity ownership, and action routing.
///
/// `MacHooRegistry` is `@Observable` on the main actor so SwiftUI host shells can render
/// live plugin catalogs and notch activities directly with per-property invalidation.
@MainActor
@Observable
public final class MacHooRegistry {
    /// Snapshot of all registered plugins in registration order.
    public private(set) var pluginInfos: [RegisteredPluginInfo] = []

    /// Active notch activities across all enabled plugins, sorted by priority and recency.
    public private(set) var activeActivities: [NotchActivity] = []

    /// Active host display surface environment shared with all scoped plugin contexts.
    public var environment: HostEnvironmentInfo

    @ObservationIgnored
    private var entries: [String: PluginEntry] = [:]

    @ObservationIgnored
    private var registrationOrder: [String] = []

    @ObservationIgnored
    private var activitiesByQualifiedID: [String: NotchActivity] = [:]

    @ObservationIgnored
    private let storageFactory: @Sendable (String) -> any PluginStorage

    @ObservationIgnored
    private let outboundActionHandler: (@MainActor (PluginAction) async throws -> Void)?

    /// Creates a host plugin registry.
    ///
    /// - Parameters:
    ///   - environment: Initial display surface environment snapshot.
    ///   - storageFactory: Factory creating an isolated ``PluginStorage`` for each plugin ID.
    ///     Defaults to per-plugin ``InMemoryPluginStorage``.
    ///   - outboundActionHandler: Optional handler invoked when a plugin calls
    ///     ``MacHooHostContext/dispatch(_:)``.
    public init(
        environment: HostEnvironmentInfo = .default,
        storageFactory: @escaping @Sendable (String) -> any PluginStorage = {
            InMemoryPluginStorage(pluginID: $0)
        },
        outboundActionHandler: (@MainActor (PluginAction) async throws -> Void)? = nil
    ) {
        self.environment = environment
        self.storageFactory = storageFactory
        self.outboundActionHandler = outboundActionHandler
    }

    // MARK: - Registration & Lifecycle

    /// Validates and registers a plugin without activating it yet.
    ///
    /// - Throws: ``MacHooError/invalidManifest(reason:)`` if the manifest fails validation, or
    ///   ``MacHooError/duplicatePluginID(_:)`` if a plugin with the same ID is already registered.
    public func register(_ plugin: any MacHooPlugin) throws {
        let manifest = plugin.manifest
        try manifest.validate()

        if entries[manifest.id] != nil {
            throw MacHooError.duplicatePluginID(manifest.id)
        }

        let storage = storageFactory(manifest.id)
        let context = RegistryHostContext(
            pluginID: manifest.id,
            storage: storage,
            registry: self
        )

        entries[manifest.id] = PluginEntry(
            plugin: plugin,
            context: context,
            state: .registered
        )
        registrationOrder.append(manifest.id)
        refreshPluginInfos()
    }

    /// Enables a registered plugin and invokes ``MacHooPlugin/activate(in:)``.
    ///
    /// Enabling an already active plugin is a no-op. If activation throws, any activities
    /// published during activation are dismissed and the plugin transitions to
    /// ``PluginLifecycleState/failed``.
    public func enable(pluginID: String) async throws {
        guard let entry = entries[pluginID] else {
            throw MacHooError.pluginNotFound(pluginID)
        }

        if entry.state == .active {
            return
        }

        if let inFlight = entry.activationTask {
            try await inFlight.value
            return
        }

        entry.generation &+= 1
        let expectedGeneration = entry.generation
        let plugin = entry.plugin
        let context = entry.context

        let task = Task<Void, any Error> { @MainActor in
            try await plugin.activate(in: context)
        }
        entry.activationTask = task

        do {
            try await task.value
            guard let current = entries[pluginID], current.generation == expectedGeneration else {
                dismissAllActivities(for: pluginID)
                return
            }
            current.activationTask = nil
            current.state = .active
            refreshPluginInfos()
        } catch {
            dismissAllActivities(for: pluginID)
            if let current = entries[pluginID], current.generation == expectedGeneration {
                current.activationTask = nil
                current.state = .failed
                refreshPluginInfos()
            }
            throw error
        }
    }

    /// Disables an active plugin, invokes ``MacHooPlugin/deactivate()``, and dismisses all of
    /// its published activities.
    ///
    /// Disabling an already inactive plugin clears any residual activities and returns cleanly.
    public func disable(pluginID: String) async throws {
        guard let entry = entries[pluginID] else {
            throw MacHooError.pluginNotFound(pluginID)
        }

        let wasActive = entry.state == .active
        entry.generation &+= 1
        entry.activationTask?.cancel()
        entry.activationTask = nil
        if wasActive {
            await entry.plugin.deactivate()
        }

        dismissAllActivities(for: pluginID)
        if let current = entries[pluginID] {
            current.state = .registered
            refreshPluginInfos()
        }
    }

    /// Disables (if active) and removes a registered plugin from the registry.
    public func unregister(pluginID: String) async throws {
        guard entries[pluginID] != nil else {
            throw MacHooError.pluginNotFound(pluginID)
        }

        try await disable(pluginID: pluginID)
        entries.removeValue(forKey: pluginID)
        registrationOrder.removeAll { $0 == pluginID }
        refreshPluginInfos()
    }

    /// Cleanly deactivates all active plugins in reverse registration order, dismisses all
    /// activities, and empties the registry.
    public func tearDownAll() async {
        let orderedIDs = Array(registrationOrder.reversed())
        for pluginID in orderedIDs {
            if let entry = entries[pluginID] {
                entry.generation &+= 1
                entry.activationTask?.cancel()
                entry.activationTask = nil
                if entry.state == .active {
                    await entry.plugin.deactivate()
                }
            }
            dismissAllActivities(for: pluginID)
        }

        entries.removeAll()
        registrationOrder.removeAll()
        activitiesByQualifiedID.removeAll()
        refreshActiveActivities()
        refreshPluginInfos()
    }

    // MARK: - Queries

    /// Returns the registered plugin instance matching `id`, if present.
    public func plugin(id: String) -> (any MacHooPlugin)? {
        entries[id]?.plugin
    }

    /// Returns the manifest for `pluginID`, if registered.
    public func manifest(for pluginID: String) -> PluginManifest? {
        entries[pluginID]?.plugin.manifest
    }

    /// Returns the lifecycle state for `pluginID`, if registered.
    public func state(for pluginID: String) -> PluginLifecycleState? {
        entries[pluginID]?.state
    }

    /// Returns `true` when `pluginID` is registered and currently active.
    public func isEnabled(pluginID: String) -> Bool {
        entries[pluginID]?.state == .active
    }

    /// Returns registered plugin manifests belonging to `category` in registration order.
    public func plugins(in category: PluginCategory) -> [PluginManifest] {
        registrationOrder.compactMap { id in
            guard let manifest = entries[id]?.plugin.manifest, manifest.category == category else {
                return nil
            }
            return manifest
        }
    }

    /// Returns commands exposed by plugins, defaulting to active plugins only.
    public func allCommands(includeDisabled: Bool = false) -> [(pluginID: String, command: PluginCommand)] {
        registrationOrder.flatMap { id -> [(pluginID: String, command: PluginCommand)] in
            guard let entry = entries[id], includeDisabled || entry.state == .active else {
                return []
            }
            return entry.plugin.commands.map { (pluginID: id, command: $0) }
        }
    }

    /// Returns keyboard shortcuts offered by plugins, defaulting to active plugins only.
    public func allShortcuts(includeDisabled: Bool = false) -> [(pluginID: String, shortcut: ShortcutDescriptor)] {
        registrationOrder.flatMap { id -> [(pluginID: String, shortcut: ShortcutDescriptor)] in
            guard let entry = entries[id], includeDisabled || entry.state == .active else {
                return []
            }
            return entry.plugin.shortcuts.map { (pluginID: id, shortcut: $0) }
        }
    }

    /// Returns Settings pages supplied by plugins, defaulting to active plugins only.
    public func allSettingsPages(includeDisabled: Bool = false) -> [(pluginID: String, page: SettingsPage)] {
        registrationOrder.compactMap { id in
            guard
                let entry = entries[id],
                includeDisabled || entry.state == .active,
                let page = entry.plugin.settingsPage
            else {
                return nil
            }
            return (pluginID: id, page: page)
        }
    }

    /// Returns the scoped ``PluginStorage`` assigned to `pluginID`, if registered.
    public func storage(for pluginID: String) -> (any PluginStorage)? {
        entries[pluginID]?.context.storage
    }

    /// Returns active activities owned by `pluginID`, sorted by priority and recency.
    public func activities(for pluginID: String) -> [NotchActivity] {
        activeActivities.filter { $0.pluginID == pluginID }
    }

    /// Returns a specific active activity belonging to `pluginID`, if present.
    public func activity(pluginID: String, id activityID: String) -> NotchActivity? {
        activitiesByQualifiedID["\(pluginID).\(activityID)"]
    }

    // MARK: - Action Routing

    /// Routes an incoming ``PluginAction`` to its target active plugin.
    ///
    /// - Throws: ``MacHooError/pluginNotFound(_:)`` if the plugin is unregistered or
    ///   ``MacHooError/pluginNotActive(_:)`` if it is not currently enabled.
    public func sendAction(_ action: PluginAction) async throws {
        guard let entry = entries[action.pluginID] else {
            throw MacHooError.pluginNotFound(action.pluginID)
        }
        guard entry.state == .active else {
            throw MacHooError.pluginNotActive(action.pluginID)
        }
        try await entry.plugin.handleAction(action, in: entry.context)
    }

    // MARK: - Internal Scoped Context Mutations

    fileprivate func publishActivity(_ activity: NotchActivity, for pluginID: String) throws {
        try verifyOwnership(activity: activity, expectedPluginID: pluginID)
        try activity.validate()

        if activity.state == .dismissed {
            activitiesByQualifiedID.removeValue(forKey: activity.qualifiedID)
        } else {
            activitiesByQualifiedID[activity.qualifiedID] = activity
        }
        refreshActiveActivities()
    }

    fileprivate func updateActivity(_ activity: NotchActivity, for pluginID: String) throws {
        try verifyOwnership(activity: activity, expectedPluginID: pluginID)
        try activity.validate()

        guard activitiesByQualifiedID[activity.qualifiedID] != nil else {
            throw MacHooError.activityNotFound(pluginID: pluginID, activityID: activity.id)
        }

        if activity.state == .dismissed {
            activitiesByQualifiedID.removeValue(forKey: activity.qualifiedID)
        } else {
            activitiesByQualifiedID[activity.qualifiedID] = activity
        }
        refreshActiveActivities()
    }

    fileprivate func dismissActivity(pluginID: String, id activityID: String) {
        let key = "\(pluginID).\(activityID)"
        guard activitiesByQualifiedID.removeValue(forKey: key) != nil else { return }
        refreshActiveActivities()
    }

    fileprivate func dismissAllActivities(for pluginID: String) {
        let previousCount = activitiesByQualifiedID.count
        activitiesByQualifiedID = activitiesByQualifiedID.filter { $0.value.pluginID != pluginID }
        if activitiesByQualifiedID.count != previousCount {
            refreshActiveActivities()
        }
    }

    fileprivate func dispatchOutboundAction(_ action: PluginAction) async throws {
        if let outboundActionHandler {
            try await outboundActionHandler(action)
        }
    }

    private func verifyOwnership(activity: NotchActivity, expectedPluginID: String) throws(MacHooError) {
        guard activity.pluginID == expectedPluginID else {
            throw .pluginIDMismatch(expected: expectedPluginID, actual: activity.pluginID)
        }
    }

    private func refreshPluginInfos() {
        pluginInfos = registrationOrder.compactMap { id in
            guard let entry = entries[id] else { return nil }
            return RegisteredPluginInfo(
                manifest: entry.plugin.manifest,
                state: entry.state,
                commands: entry.plugin.commands,
                shortcuts: entry.plugin.shortcuts,
                hasSettingsPage: entry.plugin.settingsPage != nil
            )
        }
    }

    private func refreshActiveActivities() {
        activeActivities = activitiesByQualifiedID.values.sorted { lhs, rhs in
            if lhs.priority != rhs.priority {
                return lhs.priority > rhs.priority
            }
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            return lhs.qualifiedID < rhs.qualifiedID
        }
    }
}

@MainActor
private final class PluginEntry {
    let plugin: any MacHooPlugin
    let context: RegistryHostContext
    var state: PluginLifecycleState
    var generation: UInt64 = 0
    var activationTask: Task<Void, any Error>?

    init(
        plugin: any MacHooPlugin,
        context: RegistryHostContext,
        state: PluginLifecycleState
    ) {
        self.plugin = plugin
        self.context = context
        self.state = state
    }
}

@MainActor
private final class RegistryHostContext: MacHooHostContext {
    let pluginID: String
    let storage: any PluginStorage
    private weak var registry: MacHooRegistry?

    init(
        pluginID: String,
        storage: any PluginStorage,
        registry: MacHooRegistry
    ) {
        self.pluginID = pluginID
        self.storage = storage
        self.registry = registry
    }

    var environment: HostEnvironmentInfo {
        registry?.environment ?? .default
    }

    func publish(_ activity: NotchActivity) throws {
        guard let registry else { throw MacHooError.pluginNotActive(pluginID) }
        try registry.publishActivity(activity, for: pluginID)
    }

    func update(_ activity: NotchActivity) throws {
        guard let registry else { throw MacHooError.pluginNotActive(pluginID) }
        try registry.updateActivity(activity, for: pluginID)
    }

    func dismissActivity(id activityID: String) {
        registry?.dismissActivity(pluginID: pluginID, id: activityID)
    }

    func dismissAllActivities() {
        registry?.dismissAllActivities(for: pluginID)
    }

    func dispatch(_ action: PluginAction) async throws {
        guard let registry else { throw MacHooError.pluginNotActive(pluginID) }
        try await registry.dispatchOutboundAction(action)
    }

    func activeActivities() -> [NotchActivity] {
        registry?.activities(for: pluginID) ?? []
    }
}
