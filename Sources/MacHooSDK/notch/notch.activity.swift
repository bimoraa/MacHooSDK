import SwiftUI

/// Presentation tiers supported by notch and Dynamic Island hosts.
public enum NotchPresentationTier: String, CaseIterable, Sendable, Hashable, Codable {

    /// Minimal flanking indicators beside the notch or camera cutout when collapsed.
    case compact

    /// Transient pill or banner surface for alerts, progress, or status updates.
    case banner

    /// Full interactive panel opened by the user.
    case expanded

}

/// Scheduling priority used by hosts when multiple activities compete for surface visibility.
public enum NotchActivityPriority: Int, CaseIterable, Comparable, Sendable, Hashable, Codable {

    /// Background informational indicator.
    case low = 0

    /// Standard ongoing plugin activity.
    case normal = 50

    /// Active user-initiated session (for example, a timer, call, or recording).
    case high = 75

    /// Time-sensitive alert requiring immediate attention.
    case urgent = 100

    public static func < (lhs: Self, rhs: Self) -> Bool {

        lhs.rawValue < rhs.rawValue

    }

}

/// Visual chrome hint communicated to the host renderer.
public enum NotchActivityStyle: String, CaseIterable, Sendable, Hashable, Codable {

    /// Default neutral dark notch chrome.
    case standard

    /// Accent-tinted styling highlighting an active session.
    case accent

    /// Continuous live telemetry or media style.
    case live

    /// Prominent transient alert presentation.
    case alert

}

/// Lifecycle state of an individual notch activity.
public enum NotchActivityState: String, CaseIterable, Sendable, Hashable, Codable {

    /// Currently active and eligible for display.
    case active

    /// Temporarily paused while remaining pinned or resumable.
    case paused

    /// Finished; hosts may show a brief completion banner before clearing.
    case completed

    /// Dismissed and no longer presented.
    case dismissed

}

/// Value-type descriptor representing a plugin's live presence across notch and Dynamic Island tiers.
///
/// Provide declarative `content` for native host rendering and IPC compatibility, or attach custom
/// SwiftUI `NotchViewSlot` builders for `compactLeading`, `compactTrailing`, `banner`, and `expanded`.
public struct NotchActivity: Sendable, Identifiable {

    /// Plugin-local identifier unique within the owning plugin.
    public let id: String

    /// Reverse-DNS identifier of the plugin that owns this activity.
    public let pluginID: String

    /// Display priority relative to competing activities.
    public var priority: NotchActivityPriority

    /// Visual chrome style hint.
    public var style: NotchActivityStyle

    /// Current activity lifecycle state.
    public var state: NotchActivityState

    /// Camera cutout layout preference.
    public var cameraCutoutLayout: CameraCutoutLayout

    /// Optional declarative content rendered directly or used as a fallback for tiers without custom slots.
    public var content: NotchContent?

    /// Explicit presentation tiers requested by this activity.
    public var supportedTiers: Set<NotchPresentationTier>

    /// Optional custom SwiftUI view rendered on the leading side of the compact notch or island.
    public var compactLeading: NotchViewSlot?

    /// Optional custom SwiftUI view rendered on the trailing side of the compact notch or island.
    public var compactTrailing: NotchViewSlot?

    /// Optional custom SwiftUI view rendered in the transient banner tier.
    public var banner: NotchViewSlot?

    /// Optional custom SwiftUI view rendered in the expanded panel tier.
    public var expanded: NotchViewSlot?

    /// Lightweight string metadata attached to the activity.
    public var metadata: [String: String]

    /// Timestamp of the latest activity update.
    public var updatedAt: Date

    /// Host-unique key scoping `id` to `pluginID` so separate plugins never collide.
    public var qualifiedID: String {

        "\(pluginID).\(id)"

    }

    /// `true` when at least one custom SwiftUI `NotchViewSlot` is attached.
    public var hasCustomViews: Bool {

        compactLeading != nil || compactTrailing != nil || banner != nil || expanded != nil

    }

    /// Creates a notch activity descriptor.
    public init(
        id: String,
        pluginID: String,
        priority: NotchActivityPriority = .normal,
        style: NotchActivityStyle = .standard,
        state: NotchActivityState = .active,
        cameraCutoutLayout: CameraCutoutLayout = .automatic,
        content: NotchContent? = nil,
        supportedTiers: Set<NotchPresentationTier> = [.compact, .banner, .expanded],
        compactLeading: NotchViewSlot? = nil,
        compactTrailing: NotchViewSlot? = nil,
        banner: NotchViewSlot? = nil,
        expanded: NotchViewSlot? = nil,
        metadata: [String: String] = [:],
        updatedAt: Date = Date()
    ) {

        self.id                 = id
        self.pluginID           = pluginID
        self.priority           = priority
        self.style              = style
        self.state              = state
        self.cameraCutoutLayout = cameraCutoutLayout
        self.content            = content
        self.supportedTiers     = supportedTiers
        self.compactLeading     = compactLeading
        self.compactTrailing    = compactTrailing
        self.banner             = banner
        self.expanded           = expanded
        self.metadata           = metadata
        self.updatedAt          = updatedAt

    }

    /// Returns a copy with a custom SwiftUI view attached to the compact leading slot.
    public func compactLeading<Content: View>(
        @ViewBuilder _ view: @escaping @MainActor @Sendable () -> Content
    ) -> Self {

        var copy = self
        copy.compactLeading = NotchViewSlot(view)
        copy.supportedTiers.insert(.compact)

        return copy

    }

    /// Returns a copy with a custom SwiftUI view attached to the compact trailing slot.
    public func compactTrailing<Content: View>(
        @ViewBuilder _ view: @escaping @MainActor @Sendable () -> Content
    ) -> Self {

        var copy = self
        copy.compactTrailing = NotchViewSlot(view)
        copy.supportedTiers.insert(.compact)

        return copy

    }

    /// Returns a copy with a custom SwiftUI view attached to the transient banner slot.
    public func banner<Content: View>(
        @ViewBuilder _ view: @escaping @MainActor @Sendable () -> Content
    ) -> Self {

        var copy = self
        copy.banner = NotchViewSlot(view)
        copy.supportedTiers.insert(.banner)

        return copy

    }

    /// Returns a copy with a custom SwiftUI view attached to the expanded panel slot.
    public func expanded<Content: View>(
        @ViewBuilder _ view: @escaping @MainActor @Sendable () -> Content
    ) -> Self {

        var copy = self
        copy.expanded = NotchViewSlot(view)
        copy.supportedTiers.insert(.expanded)

        return copy

    }

    /// Validates required identifiers, presentation tiers, and declarative content bounds.
    public func validate() throws(MacHooError) {

        if id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {

            throw .invalidActivity(reason: "Activity id must not be empty.")

        }

        try PluginManifest.validatePluginID(pluginID)

        if supportedTiers.isEmpty {

            throw .invalidActivity(reason: "Activity must declare at least one supported presentation tier.")

        }

        if content == nil && !hasCustomViews {

            throw .invalidActivity(
                reason: "Activity must supply declarative NotchContent or at least one custom NotchViewSlot."
            )

        }

        if let content {

            try content.validate()

        }

    }

}
