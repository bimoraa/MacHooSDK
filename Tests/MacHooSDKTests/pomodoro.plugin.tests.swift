import Foundation
import MacHooSDK
import MacHooSDKTesting
import PomodoroPlugin
import Testing

@Suite("PomodoroPlugin Example")
@MainActor
struct PomodoroPluginTests {

    @Test("PomodoroPlugin restores settings, drives timer actions, and cleans up on teardown")
    func pomodoroEndToEnd() async throws {

        let harness = PluginTestHarness(
            environment: HostEnvironmentInfo(
                surfaceKind: .dynamicIsland,
                cameraCutout: .standardPill
            )
        )
        let plugin   = PomodoroPlugin()
        let manifest = try await harness.load(plugin)

        #expect(manifest.id == "dev.machoo.example.pomodoro")
        #expect(plugin.focusMinutes == 25)
        #expect(plugin.formattedRemaining == "25:00")
        #expect(plugin.settingsPage?.makeView() != nil)

        let initialActivity = try #require(
            harness.registry.activity(pluginID: manifest.id, id: "session")
        )
        #expect(initialActivity.cameraCutoutLayout == .flankCamera)
        #expect(initialActivity.state == .paused)
        #expect(initialActivity.compactLeading?.makeView() != nil)
        #expect(initialActivity.compactTrailing?.makeView() != nil)

        try await harness.send(actionID: "setDuration", to: manifest.id, parameters: ["minutes": "1"])
        #expect(plugin.focusMinutes == 1)
        #expect(plugin.formattedRemaining == "01:00")
        #expect(try harness.registry.storage(for: manifest.id)?.value(forKey: "focusMinutes", as: Int.self) == 1)

        try await harness.send(actionID: "toggle", to: manifest.id)
        #expect(plugin.isRunning)

        for _ in 0..<60 {

            try await harness.send(actionID: "tick", to: manifest.id)

        }

        #expect(plugin.remainingSeconds == 0)
        #expect(harness.registry.activity(pluginID: manifest.id, id: "session")?.state == .completed)

        try await harness.send(actionID: "reset", to: manifest.id)
        #expect(!plugin.isRunning)
        #expect(plugin.formattedRemaining == "01:00")

        try await harness.registry.disable(pluginID: manifest.id)
        #expect(harness.registry.activeActivities.isEmpty)

        try await harness.registry.enable(pluginID: manifest.id)
        #expect(plugin.focusMinutes == 1)
        #expect(plugin.formattedRemaining == "01:00")

        await harness.tearDown()
        #expect(harness.registry.pluginInfos.isEmpty)
        #expect(harness.registry.activeActivities.isEmpty)

    }

}
