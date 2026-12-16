import Foundation

/// Functional grouping used by hosts to organize plugins and Settings pages.
public enum PluginCategory: String, CaseIterable, Sendable, Hashable, Codable, Identifiable {

    /// Timers, focus sessions, notes, and task workflows.
    case productivity

    /// Playback controls, audio visualizers, and media integrations.
    case media

    /// General-purpose desktop and notch tools.
    case utilities

    /// Build status, coding workflows, and developer tools.
    case developer

    /// Messaging, calls, and notification integrations.
    case communication

    /// Hardware, battery, device, and system monitors.
    case system

    /// File transfers, quick drops, and download tracking.
    case files

    /// Assistant workflows and generative AI integrations.
    case ai

    public var id: String { rawValue }

    /// Display title shown in catalog headings and filters.
    public var displayName: String {

        switch self {
        case .productivity:  "Productivity"
        case .media:         "Media"
        case .utilities:     "Utilities"
        case .developer:     "Developer"
        case .communication: "Communication"
        case .system:        "System"
        case .files:         "Files"
        case .ai:            "AI"
        }

    }

    /// Default SF Symbol name representing this category.
    public var defaultSymbolName: String {

        switch self {
        case .productivity:  "checkmark.circle"
        case .media:         "play.circle"
        case .utilities:     "wrench.and.screwdriver"
        case .developer:     "hammer"
        case .communication: "bubble.left.and.bubble.right"
        case .system:        "gearshape"
        case .files:         "folder"
        case .ai:            "sparkles"
        }

    }

}

/// Capabilities declared by a plugin so hosts can disclose requirements before activation.
public enum PluginPermission: String, CaseIterable, Sendable, Hashable, Codable, Identifiable {

    /// Post or react to user notifications.
    case notifications

    /// Perform outbound network requests.
    case network

    /// Read or write user-selected files.
    case files

    /// Read or write the system pasteboard.
    case clipboard

    /// Read calendar events or reminders.
    case calendar

    /// Inspect or control media playback through public APIs.
    case mediaControl

    /// Register global keyboard shortcuts.
    case shortcuts

    /// Communicate with an out-of-process binary or CLI over local IPC.
    case ipc

    public var id: String { rawValue }

    /// Short display label for permission disclosure UI.
    public var displayName: String {

        switch self {
        case .notifications: "Notifications"
        case .network:       "Network Access"
        case .files:         "File Access"
        case .clipboard:     "Clipboard"
        case .calendar:      "Calendar"
        case .mediaControl:  "Media Control"
        case .shortcuts:     "Keyboard Shortcuts"
        case .ipc:           "Local Process IPC"
        }

    }

}

/// Modifier keys associated with a `ShortcutDescriptor`.
public struct KeyModifiers: OptionSet, Sendable, Hashable {

    public let rawValue: UInt8

    public init(rawValue: UInt8) {

        self.rawValue = rawValue

    }

    /// The Control (⌃) modifier key.
    public static let control = KeyModifiers(rawValue: 1 << 0)

    /// The Option (⌥) modifier key.
    public static let option  = KeyModifiers(rawValue: 1 << 1)

    /// The Shift (⇧) modifier key.
    public static let shift   = KeyModifiers(rawValue: 1 << 2)

    /// The Command (⌘) modifier key.
    public static let command = KeyModifiers(rawValue: 1 << 3)

    /// Standard macOS modifier glyph string in Apple's canonical order (`⌃⌥⇧⌘`).
    public var displaySymbols: String {

        var result = ""
        if contains(.control) { result.append("⌃") }
        if contains(.option) { result.append("⌥") }
        if contains(.shift) { result.append("⇧") }
        if contains(.command) { result.append("⌘") }

        return result

    }

}

extension KeyModifiers: Codable {

    private enum Token: String, Codable {

        case control
        case option
        case shift
        case command

    }

    public init(from decoder: any Decoder) throws {

        let container = try decoder.singleValueContainer()
        let tokens    = try container.decode([Token].self)
        var value     = KeyModifiers()

        for token in tokens {

            switch token {
            case .control: value.insert(.control)
            case .option:  value.insert(.option)
            case .shift:   value.insert(.shift)
            case .command: value.insert(.command)
            }

        }

        self = value

    }

    public func encode(to encoder: any Encoder) throws {

        var tokens: [Token] = []
        if contains(.control) { tokens.append(.control) }
        if contains(.option) { tokens.append(.option) }
        if contains(.shift) { tokens.append(.shift) }
        if contains(.command) { tokens.append(.command) }

        var container = encoder.singleValueContainer()
        try container.encode(tokens)

    }

}

/// Declarative description of a keyboard shortcut offered by a plugin.
public struct ShortcutDescriptor: Sendable, Hashable, Codable, Identifiable {

    /// Plugin-scoped action identifier invoked when the shortcut triggers.
    public let id: String

    /// Display title shown in Settings or shortcut sheets.
    public let title: String

    /// Primary key equivalent (for example, `"p"`, `"space"`, or `"1"`).
    public let key: String

    /// Modifier keys combined with `key`.
    public let modifiers: KeyModifiers

    /// Creates a shortcut descriptor.
    public init(
        id: String,
        title: String,
        key: String,
        modifiers: KeyModifiers
    ) {

        self.id        = id
        self.title     = title
        self.key       = key
        self.modifiers = modifiers

    }

    /// Formatted macOS shortcut label (for example, `"⌃⌥P"` or `"⌘⇧Space"`).
    public var displayString: String {

        let formattedKey: String
        switch key.lowercased() {
        case "space":               formattedKey = "Space"
        case "return", "enter":     formattedKey = "↩"
        case "escape", "esc":       formattedKey = "⎋"
        case "tab":                 formattedKey = "⇥"
        case "delete", "backspace": formattedKey = "⌫"
        default:                    formattedKey = key.uppercased()
        }

        return "\(modifiers.displaySymbols)\(formattedKey)"

    }

}

/// Declarative command exposed by a plugin to host command palettes, menus, or quick launchers.
public struct PluginCommand: Sendable, Hashable, Codable, Identifiable {

    /// Plugin-scoped action identifier routed to `MacHooPlugin.handleAction(_:in:)`.
    public let id: String

    /// Primary command label shown to users.
    public let title: String

    /// Optional secondary description for search or subtitles.
    public let subtitle: String?

    /// SF Symbol name displayed alongside the command.
    public let symbolName: String

    /// Optional default keyboard shortcut associated with the command.
    public let defaultShortcut: ShortcutDescriptor?

    /// Creates a command descriptor.
    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        symbolName: String = "command",
        defaultShortcut: ShortcutDescriptor? = nil
    ) {

        self.id              = id
        self.title           = title
        self.subtitle        = subtitle
        self.symbolName      = symbolName
        self.defaultShortcut = defaultShortcut

    }

}
