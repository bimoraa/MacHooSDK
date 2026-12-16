import SwiftUI

/// Descriptor for a plugin-provided Settings page rendered inside the host Preferences UI.
public struct SettingsPage: Sendable, Identifiable {

    /// Stable page identifier (commonly the owning plugin's identifier).
    public let id: String

    /// Page title displayed in the Settings sidebar and header.
    public let title: String

    /// Optional short subtitle describing the plugin's preferences.
    public let subtitle: String?

    /// SF Symbol icon rendered beside the title in Settings.
    public let symbolName: String

    /// Settings grouping category.
    public let category: PluginCategory

    private let contentBuilder: @MainActor @Sendable () -> AnyView

    /// Creates a Settings page descriptor with a SwiftUI body builder.
    public init<Content: View>(
        id: String,
        title: String,
        subtitle: String? = nil,
        symbolName: String = "gearshape",
        category: PluginCategory = .utilities,
        @ViewBuilder content: @escaping @MainActor @Sendable () -> Content
    ) {

        self.id             = id
        self.title          = title
        self.subtitle       = subtitle
        self.symbolName     = symbolName
        self.category       = category
        self.contentBuilder = { AnyView(content()) }

    }

    /// Instantiates the Settings page view on the main actor.
    @MainActor
    public func makeView() -> AnyView {

        contentBuilder()

    }

}
