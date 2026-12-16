import MacHooSDK
import Observation
import SwiftUI

/// Complete Pomodoro focus timer plugin built with `MacHooSDK`.
@MainActor
@Observable
public final class PomodoroPlugin: MacHooPlugin {

    public let manifest = PluginManifest(
        id: "dev.machoo.example.pomodoro",
        name: "Pomodoro Focus",
        version: "1.0.0",
        summary: "Tracks focused work sessions beside the camera cutout.",
        category: .productivity,
        symbolName: "timer",
        requiredPermissions: [.shortcuts]
    )

    public var focusMinutes                   = 25
    public private(set) var remainingSeconds  = 25 * 60
    public private(set) var isRunning         = false

    public init() {}

    public var shortcuts: [ShortcutDescriptor] {

        [ShortcutDescriptor(id: "toggle", title: "Toggle Pomodoro", key: "p", modifiers: [.control, .option])]

    }

    public var commands: [PluginCommand] {

        [
            PluginCommand(
                id: "toggle",
                title: "Start or Pause Focus",
                symbolName: "playpause",
                defaultShortcut: shortcuts.first
            ),
            PluginCommand(id: "reset", title: "Reset Focus Timer", symbolName: "arrow.counterclockwise")
        ]

    }

    public var settingsPage: SettingsPage? {

        SettingsPage(id: manifest.id, title: manifest.name, symbolName: "timer", category: .productivity) {
            PomodoroSettingsView(plugin: self)
        }

    }

    public func activate(in context: any MacHooHostContext) async throws {

        focusMinutes     = try context.storage.value(forKey: "focusMinutes", default: 25)
        remainingSeconds = focusMinutes * 60
        try publishActivity(in: context)

    }

    public func deactivate() async {

        isRunning = false

    }

    public func handleAction(_ action: PluginAction, in context: any MacHooHostContext) async throws {

        switch action.actionID {
        case "toggle":
            isRunning.toggle()
        case "reset":
            isRunning        = false
            remainingSeconds = focusMinutes * 60
        case "tick" where isRunning && remainingSeconds > 0:
            remainingSeconds -= 1
        case "setDuration":
            if let minutes = action.parameters["minutes"].flatMap(Int.init), (1...120).contains(minutes) {

                focusMinutes     = minutes
                remainingSeconds = minutes * 60
                try context.storage.set(minutes, forKey: "focusMinutes")

            }
        default:
            break
        }

        try publishActivity(in: context)

    }

    public var formattedRemaining: String {

        String(format: "%02d:%02d", remainingSeconds / 60, remainingSeconds % 60)

    }

    private func publishActivity(in context: any MacHooHostContext) throws {

        let label    = formattedRemaining
        let progress = 1.0 - (Double(remainingSeconds) / Double(max(1, focusMinutes * 60)))
        let state: NotchActivityState = remainingSeconds == 0 ? .completed : (isRunning ? .active : .paused)

        let content = NotchContent(
            title: isRunning ? "Focusing" : "Focus Ready",
            subtitle: label,
            symbolName: "timer",
            badgeText: label,
            progress: progress,
            actions: [
                NotchContentAction(id: "toggle", title: isRunning ? "Pause" : "Start", role: .primary)
            ]
        )

        let activity = NotchActivity(
            id: "session",
            pluginID: manifest.id,
            priority: isRunning ? .high : .normal,
            style: .accent,
            state: state,
            cameraCutoutLayout: .flankCamera,
            content: content
        )
        .compactLeading { Image(systemName: "timer") }
        .compactTrailing { Text(label).monospacedDigit() }

        try context.publish(activity)

    }

}

private struct PomodoroSettingsView: View {

    @Bindable var plugin: PomodoroPlugin

    var body: some View {

        Form {
            Stepper("Focus Duration: \(plugin.focusMinutes) min", value: $plugin.focusMinutes, in: 1...120)
        }

    }

}
