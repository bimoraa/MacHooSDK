import Foundation
import MacHooSDK
import MacHooSDKTesting
import SwiftUI
import Testing

@Suite("NotchActivity & Camera-Safe Surfaces")
@MainActor
struct NotchActivityTests {
    @Test("Publish, update, priority sorting, and dismissal behave consistently")
    func activityLifecycleAndSorting() throws {
        let context = MockHostContext(pluginID: "com.example.status")
        let baseDate = Date(timeIntervalSince1970: 1_700_000_000)

        let low = NotchActivity(
            id: "low",
            pluginID: "com.example.status",
            priority: .low,
            content: NotchContent(title: "Low"),
            updatedAt: baseDate.addingTimeInterval(20)
        )
        let high = NotchActivity(
            id: "high",
            pluginID: "com.example.status",
            priority: .high,
            content: NotchContent(title: "High"),
            updatedAt: baseDate
        )
        let urgent = NotchActivity(
            id: "urgent",
            pluginID: "com.example.status",
            priority: .urgent,
            content: NotchContent(title: "Urgent"),
            updatedAt: baseDate.addingTimeInterval(5)
        )

        try context.publish(low)
        try context.publish(high)
        try context.publish(urgent)

        #expect(context.activeActivities().map(\.id) == ["urgent", "high", "low"])

        var updatedHigh = high
        updatedHigh.content?.subtitle = "Updated"
        try context.update(updatedHigh)
        #expect(context.activity(id: "high")?.content?.subtitle == "Updated")
        #expect(context.updatedActivities.count == 1)

        // Updating with `.dismissed` removes the activity cleanly.
        var dismissedLow = low
        dismissedLow.state = .dismissed
        try context.update(dismissedLow)
        #expect(context.activity(id: "low") == nil)

        context.dismissActivity(id: "high")
        #expect(context.activeActivities().map(\.id) == ["urgent"])

        context.dismissAllActivities()
        #expect(context.activeActivities().isEmpty)
        #expect(context.dismissAllCount == 1)
    }

    @Test("Cross-plugin activity spoofing and unknown updates are rejected")
    func ownershipAndUpdateGuards() {
        let context = MockHostContext(pluginID: "com.example.owner")
        let spoofed = NotchActivity(
            id: "status",
            pluginID: "com.example.other",
            content: NotchContent(title: "Spoof")
        )

        #expect(throws: MacHooError.pluginIDMismatch(expected: "com.example.owner", actual: "com.example.other")) {
            try context.publish(spoofed)
        }

        let missing = NotchActivity(
            id: "nonexistent",
            pluginID: "com.example.owner",
            content: NotchContent(title: "Missing")
        )
        #expect(throws: MacHooError.activityNotFound(pluginID: "com.example.owner", activityID: "nonexistent")) {
            try context.update(missing)
        }
    }

    @Test("Activity validation catches invalid content, progress bounds, hex colors, and missing renderers")
    func activityValidationRules() {
        let emptyRenderer = NotchActivity(id: "a", pluginID: "com.example.v")
        let badProgress = NotchActivity(
            id: "b",
            pluginID: "com.example.v",
            content: NotchContent(title: "Build", progress: 1.5)
        )
        let badHex = NotchActivity(
            id: "c",
            pluginID: "com.example.v",
            content: NotchContent(title: "Build", accentHex: "#XYZ")
        )
        let dupActions = NotchActivity(
            id: "d",
            pluginID: "com.example.v",
            content: NotchContent(
                title: "Build",
                actions: [
                    NotchContentAction(id: "retry", title: "Retry"),
                    NotchContentAction(id: "retry", title: "Retry Again"),
                ]
            )
        )
        let emptyTiers = NotchActivity(
            id: "e",
            pluginID: "com.example.v",
            content: NotchContent(title: "Build"),
            supportedTiers: []
        )

        #expect(throws: MacHooError.self) { try emptyRenderer.validate() }
        #expect(throws: MacHooError.self) { try badProgress.validate() }
        #expect(throws: MacHooError.self) { try badHex.validate() }
        #expect(throws: MacHooError.self) { try dupActions.validate() }
        #expect(throws: MacHooError.self) { try emptyTiers.validate() }
    }

    @Test("Custom SwiftUI slots satisfy validation and build views on the main actor")
    func customSwiftUISlots() throws {
        let activity = NotchActivity(
            id: "visualizer",
            pluginID: "com.example.audio",
            cameraSafeLayout: .flankCamera,
            supportedTiers: []
        )
        .compactLeading { Image(systemName: "waveform") }
        .compactTrailing { Text("Live") }
        .banner { Text("Now Playing") }
        .expanded { Text("Expanded Player") }

        try activity.validate()
        #expect(activity.hasCustomViews)
        #expect(activity.supportedTiers == [.compact, .banner, .expanded])
        #expect(activity.compactLeading?.makeView() != nil)
        #expect(activity.compactTrailing?.makeView() != nil)
        #expect(activity.banner?.makeView() != nil)
        #expect(activity.expanded?.makeView() != nil)
    }

    @Test("CameraCutoutMetrics computes keepout width and below-camera clearance")
    func cameraCutoutMetrics() {
        #expect(!CameraCutoutMetrics.none.isPresent)
        #expect(CameraCutoutMetrics.none.keepoutWidth == 0)
        #expect(CameraCutoutMetrics.none.minimumBelowCameraOffset == 0)

        let pill = CameraCutoutMetrics.standardPill
        #expect(pill.isPresent)
        #expect(pill.keepoutWidth == 70)
        #expect(pill.minimumBelowCameraOffset == 31)

        let env = HostEnvironmentInfo(
            surfaceKind: .dynamicIsland,
            cameraCutout: pill,
            prefersReducedMotion: true,
            appearance: .dark
        )
        #expect(env.surfaceKind == .dynamicIsland)
        #expect(env.prefersReducedMotion)
    }
}
