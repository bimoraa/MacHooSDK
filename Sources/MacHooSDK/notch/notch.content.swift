import SwiftUI

/// Visual emphasis hint for an interactive button inside declarative `NotchContent`.
public enum ActionRole: String, CaseIterable, Sendable, Hashable, Codable {

    /// Standard neutral button.
    case standard

    /// Prominent primary action button.
    case primary

    /// Destructive action button (for example, stop, cancel, or delete).
    case destructive

}

/// Declarative action button rendered by the host inside a banner or expanded notch activity.
public struct NotchContentAction: Sendable, Hashable, Codable, Identifiable {

    /// Action identifier routed back to the owning plugin via `PluginAction`.
    public let id: String

    /// Concise button label.
    public let title: String

    /// Optional SF Symbol displayed alongside or instead of the title.
    public let symbolName: String?

    /// Visual emphasis of the button.
    public let role: ActionRole

    /// Creates a declarative notch content action.
    public init(
        id: String,
        title: String,
        symbolName: String? = nil,
        role: ActionRole = .standard
    ) {

        self.id         = id
        self.title      = title
        self.symbolName = symbolName
        self.role       = role

    }

}

/// Declarative, serializable content model rendered natively by the host across notch tiers.
///
/// Both compile-time SwiftPM plugins and out-of-process IPC clients can publish `NotchContent`
/// without authoring custom SwiftUI views. Compile-time plugins can also override individual
/// tiers with `NotchViewSlot` builders on `NotchActivity`.
public struct NotchContent: Sendable, Hashable, Codable {

    /// Primary title displayed in banners and expanded surfaces.
    public var title: String

    /// Optional secondary status line (for example, `"24:59"` or `"Building target..."`).
    public var subtitle: String?

    /// Optional SF Symbol name rendered as the leading indicator.
    public var symbolName: String?

    /// Short compact trailing label (for example, `"25m"` or `"84%"`).
    public var badgeText: String?

    /// Optional normalized progress value in `0.0...1.0`.
    public var progress: Double?

    /// Optional CSS-style 6- or 8-digit hex accent color hint (for example, `"#FF6B35"`).
    public var accentHex: String?

    /// Optional interactive actions presented by the host.
    public var actions: [NotchContentAction]

    /// Creates declarative notch content.
    public init(
        title: String,
        subtitle: String? = nil,
        symbolName: String? = nil,
        badgeText: String? = nil,
        progress: Double? = nil,
        accentHex: String? = nil,
        actions: [NotchContentAction] = []
    ) {

        self.title      = title
        self.subtitle   = subtitle
        self.symbolName = symbolName
        self.badgeText  = badgeText
        self.progress   = progress
        self.accentHex  = accentHex
        self.actions    = actions

    }

    /// Validates required fields, progress bounds, hex color syntax, and action uniqueness.
    public func validate() throws(MacHooError) {

        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {

            throw .invalidActivity(reason: "NotchContent title must not be empty.")

        }

        if let progress {

            guard progress.isFinite, progress >= 0, progress <= 1 else {

                throw .invalidActivity(reason: "NotchContent progress must be a finite value between 0.0 and 1.0.")

            }

        }

        if let accentHex, !Self.isValidHexColor(accentHex) {

            throw .invalidActivity(
                reason: "NotchContent accentHex '\(accentHex)' must be a 6- or 8-digit hex string (e.g. '#FF6B35')."
            )

        }

        var seenActionIDs = Set<String>()
        for action in actions {

            if action.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {

                throw .invalidActivity(reason: "NotchContentAction id must not be empty.")

            }

            if action.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {

                throw .invalidActivity(reason: "NotchContentAction title must not be empty.")

            }

            if !seenActionIDs.insert(action.id).inserted {

                throw .invalidActivity(reason: "Duplicate NotchContentAction id '\(action.id)'.")

            }

        }

    }

    private static func isValidHexColor(_ hex: String) -> Bool {

        let stripped = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard stripped.count == 6 || stripped.count == 8 else { return false }

        return stripped.unicodeScalars.allSatisfy { scalar in
            (scalar.value >= 48 && scalar.value <= 57)
                || (scalar.value >= 65 && scalar.value <= 70)
                || (scalar.value >= 97 && scalar.value <= 102)
        }

    }

}

/// Type-erased main-actor SwiftUI view builder for a single notch presentation slot.
public struct NotchViewSlot: Sendable {

    private let builder: @MainActor @Sendable () -> AnyView

    /// Stores a SwiftUI view builder for host rendering.
    public init<Content: View>(
        @ViewBuilder _ content: @escaping @MainActor @Sendable () -> Content
    ) {

        self.builder = { AnyView(content()) }

    }

    /// Instantiates the SwiftUI view on the main actor.
    @MainActor
    public func makeView() -> AnyView {

        builder()

    }

}
