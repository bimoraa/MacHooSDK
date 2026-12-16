import Foundation
import MacHooSDK

/// Lightweight in-memory ``MacHooHostContext`` test double for unit-testing plugins
/// without launching a host application.
///
/// Records every published, updated, and dismissed activity as well as every dispatched action,
/// and enforces the same ownership and validation rules as ``MacHooRegistry``.
@MainActor
public final class MockHostContext: MacHooHostContext {
    public let pluginID: String
    public var environment: HostEnvironmentInfo
    public let storage: any PluginStorage

    /// Chronological log of every activity passed to ``publish(_:)``.
    public private(set) var publishedActivities: [NotchActivity] = []

    /// Chronological log of every activity passed to ``update(_:)``.
    public private(set) var updatedActivities: [NotchActivity] = []

    /// Chronological log of activity IDs passed to ``dismissActivity(id:)``.
    public private(set) var dismissedActivityIDs: [String] = []

    /// Number of times ``dismissAllActivities()`` has been called.
    public private(set) var dismissAllCount: Int = 0

    /// Chronological log of actions passed to ``dispatch(_:)``.
    public private(set) var dispatchedActions: [PluginAction] = []

    /// Optional one-shot error injected on the next call to ``publish(_:)``.
    public var nextPublishError: (any Error)?

    /// Optional one-shot error injected on the next call to ``dispatch(_:)``.
    public var nextDispatchError: (any Error)?

    private var activeByID: [String: NotchActivity] = [:]

    /// Creates a mock host context scoped to `pluginID`.
    public init(
        pluginID: String,
        environment: HostEnvironmentInfo = .default,
        storage: (any PluginStorage)? = nil
    ) {
        self.pluginID = pluginID
        self.environment = environment
        self.storage = storage ?? InMemoryPluginStorage(pluginID: pluginID)
    }

    public func publish(_ activity: NotchActivity) throws {
        if let error = nextPublishError {
            nextPublishError = nil
            throw error
        }
        try verifyOwnershipAndValidate(activity)
        publishedActivities.append(activity)
        if activity.state == .dismissed {
            activeByID.removeValue(forKey: activity.id)
        } else {
            activeByID[activity.id] = activity
        }
    }

    public func update(_ activity: NotchActivity) throws {
        try verifyOwnershipAndValidate(activity)
        guard activeByID[activity.id] != nil else {
            throw MacHooError.activityNotFound(pluginID: pluginID, activityID: activity.id)
        }
        updatedActivities.append(activity)
        if activity.state == .dismissed {
            activeByID.removeValue(forKey: activity.id)
        } else {
            activeByID[activity.id] = activity
        }
    }

    public func dismissActivity(id activityID: String) {
        dismissedActivityIDs.append(activityID)
        activeByID.removeValue(forKey: activityID)
    }

    public func dismissAllActivities() {
        dismissAllCount += 1
        activeByID.removeAll()
    }

    public func dispatch(_ action: PluginAction) async throws {
        if let error = nextDispatchError {
            nextDispatchError = nil
            throw error
        }
        dispatchedActions.append(action)
    }

    public func activeActivities() -> [NotchActivity] {
        activeByID.values.sorted { lhs, rhs in
            if lhs.priority != rhs.priority {
                return lhs.priority > rhs.priority
            }
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            return lhs.id < rhs.id
        }
    }

    /// Returns the currently active activity with `id`, if present.
    public func activity(id: String) -> NotchActivity? {
        activeByID[id]
    }

    /// Clears recorded history counters without modifying active activities or storage.
    public func resetHistory() {
        publishedActivities.removeAll()
        updatedActivities.removeAll()
        dismissedActivityIDs.removeAll()
        dismissAllCount = 0
        dispatchedActions.removeAll()
    }

    private func verifyOwnershipAndValidate(_ activity: NotchActivity) throws(MacHooError) {
        guard activity.pluginID == pluginID else {
            throw .pluginIDMismatch(expected: pluginID, actual: activity.pluginID)
        }
        try activity.validate()
    }
}
