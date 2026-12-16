import Foundation

/// Primary entry point implemented by every compile-time SwiftPM plugin built for `MacHooSDK`.
///
/// Only ``manifest`` is required. All optional capabilities—commands, shortcuts, settings,
/// lifecycle hooks, and action handling—provide empty default implementations so a minimal
/// plugin takes roughly 15 lines of Swift.
@MainActor
public protocol MacHooPlugin {
    /// Static metadata identifying the plugin and its declared requirements.
    var manifest: PluginManifest { get }

    /// Commands exposed to host command palettes and quick launchers.
    var commands: [PluginCommand] { get }

    /// Keyboard shortcuts offered by the plugin.
    var shortcuts: [ShortcutDescriptor] { get }

    /// Optional Settings page presented in the host's Preferences window.
    var settingsPage: SettingsPage? { get }

    /// Called once when the host enables the plugin.
    ///
    /// Use `context` to restore persisted preferences, publish initial notch activities,
    /// or start background work owned by the plugin.
    func activate(in context: any MacHooHostContext) async throws

    /// Called when the host disables or unregisters the plugin.
    ///
    /// Cancel any tasks or timers started during ``activate(in:)``. The host registry
    /// automatically dismisses all activities published by this plugin upon deactivation.
    func deactivate() async

    /// Handles an action routed from a notch button, command palette entry, shortcut, or IPC message.
    func handleAction(_ action: PluginAction, in context: any MacHooHostContext) async throws
}

public extension MacHooPlugin {
    var commands: [PluginCommand] { [] }
    var shortcuts: [ShortcutDescriptor] { [] }
    var settingsPage: SettingsPage? { nil }

    func activate(in context: any MacHooHostContext) async throws {}
    func deactivate() async {}
    func handleAction(_ action: PluginAction, in context: any MacHooHostContext) async throws {}
}
