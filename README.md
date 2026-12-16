# MacHooSDK

A lightweight, zero-dependency Swift 6 SDK for building open-source notch and Dynamic Island plugins on macOS 14+.

`MacHooSDK` provides clean, strongly typed SwiftUI and Foundation contracts for both **compile-time SwiftPM plugins** and **out-of-process runtime helpers** (Swift, Rust, TypeScript, Python, or shell scripts over NDJSON / local IPC / URL routes).

## Requirements

- macOS 14.0+
- Swift 6.2+ (strict concurrency enabled)
- Zero external dependencies (`Foundation` + `SwiftUI` only)

## Installation

Add `MacHooSDK` to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/bimoraa/MacHooSDK.git", from: "0.1.0"),
]
```

Then add `MacHooSDK` to your plugin target and `MacHooSDKTesting` to your test target:

```swift
targets: [
    .target(
        name: "MyPlugin",
        dependencies: [
            .product(name: "MacHooSDK", package: "MacHooSDK"),
        ]
    ),
    .testTarget(
        name: "MyPluginTests",
        dependencies: [
            "MyPlugin",
            .product(name: "MacHooSDKTesting", package: "MacHooSDK"),
        ]
    ),
]
```

## Your First Plugin (Under 20 Lines)

Only `manifest` is required on `MacHooPlugin`. Commands, shortcuts, settings, lifecycle hooks, and action handling all ship with empty defaults.

```swift
import MacHooSDK

@MainActor
final class HelloPlugin: MacHooPlugin {
    let manifest = PluginManifest(
        id: "dev.example.hello",
        name: "Hello",
        version: "1.0.0",
        summary: "Shows a live greeting beside the notch.",
        category: .utilities,
        symbolName: "hand.wave"
    )

    func activate(in context: any MacHooHostContext) async throws {
        try context.publish(
            NotchActivity(
                id: "greeting",
                pluginID: manifest.id,
                cameraSafeLayout: .flankCamera,
                content: NotchContent(title: "Hello, Mac!", symbolName: "hand.wave")
            )
        )
    }
}
```

See [Examples/PomodoroPlugin/PomodoroPlugin.swift](Examples/PomodoroPlugin/PomodoroPlugin.swift) for a complete, real-world plugin with commands, keyboard shortcuts, a SwiftUI Settings page, scoped persistence, and custom compact notch views in under 60 lines.

## Dual-Mode Architecture

`MacHooSDK` separates public plugin contracts from host internals so features can live out-of-tree in two modes:

### 1. Compile-Time SwiftPM Plugins

In-process plugins conform to `MacHooPlugin` and run inside a host's `MacHooRegistry`:

| Layer | Key Types | Purpose |
| --- | --- | --- |
| **Plugin** | `MacHooPlugin`, `PluginManifest`, `PluginCategory`, `PluginPermission`, `PluginCommand`, `ShortcutDescriptor` | Identity, validation, capabilities, and lifecycle |
| **Notch** | `NotchActivity`, `NotchContent`, `NotchViewSlot`, `NotchPresentationTier`, `NotchActivityPriority`, `CameraSafeLayout`, `HostEnvironmentInfo` | Declarative and SwiftUI live activity contracts |
| **Settings** | `SettingsPage`, `PluginStorage`, `InMemoryPluginStorage`, `UserDefaultsPluginStorage` | Preferences UI and strict per-plugin key-value isolation |
| **Host** | `MacHooHostContext`, `MacHooRegistry`, `PluginAction` | Scoped ownership enforcement, lifecycle guarantees, and action routing |

**Camera-Cutout Safe Layout:** `CameraSafeLayout` (`.automatic`, `.flankCamera`, `.belowCamera`) and `CameraCutoutMetrics` make hardware notch and Dynamic Island camera keepout zones a first-class contract. Hosts inject `HostEnvironmentInfo` via both `MacHooHostContext.environment` and SwiftUI `@Environment(\.macHooEnvironment)`.

**Scoped Storage Isolation:** Plugins never access raw global `UserDefaults`. Each plugin receives a `PluginStorage` scoped strictly to its reverse-DNS `pluginID`, supporting typed `Codable` persistence and isolated cleanup.

### 2. Out-of-Process Runtime Plugins (IPC Wire Contract)

External binaries, CLIs, and scripts can drive native notch activities safely without `dlopen` using the versioned NDJSON wire contract (`MacHooWireMessage`, `MacHooProtocolVersion`, `MacHooWireCodec`) or lightweight URL routes (`MacHooURLRoute`):

```json
{
  "protocolVersion": "1.0.0",
  "requestID": "req-42",
  "sentAt": "2026-01-01T12:00:00Z",
  "type": "activity.upsert",
  "payload": {
    "activityID": "build",
    "pluginID": "dev.example.ci",
    "priority": 75,
    "style": "live",
    "state": "active",
    "cameraSafeLayout": "belowCamera",
    "supportedTiers": ["compact", "banner", "expanded"],
    "metadata": { "branch": "main" },
    "content": {
      "title": "Building Project",
      "subtitle": "Step 3 of 5",
      "symbolName": "hammer",
      "badgeText": "60%",
      "progress": 0.6,
      "actions": [
        { "id": "cancel", "title": "Cancel", "role": "destructive" }
      ]
    }
  }
}
```

Supported wire message types:
- `handshake` (`HandshakePayload`)
- `activity.upsert` (`ActivityUpsertPayload`)
- `activity.dismiss` (`ActivityDismissPayload`)
- `plugin.action` (`PluginActionPayload`)
- `ack` (`WireAckPayload`)
- `error` (`WireErrorPayload`)

Lightweight URL route format (host scheme is configurable, defaulting to `machoo`):
- Action: `machoo://plugin/<pluginID>/action/<actionID>?activity=<id>&key=value`
- Dismiss: `machoo://plugin/<pluginID>/dismiss?activity=<id>`

## Testing Your Plugin

Import `MacHooSDKTesting` to unit-test plugins with zero host app dependencies using Swift Testing:

```swift
import MacHooSDK
import MacHooSDKTesting
import Testing

@Test("Publishes greeting on activation")
@MainActor
func publishesGreeting() async throws {
    let plugin = HelloPlugin()
    let context = MockHostContext(pluginID: plugin.manifest.id)

    try await plugin.activate(in: context)

    #expect(context.activeActivities().count == 1)
    #expect(context.activity(id: "greeting")?.content?.title == "Hello, Mac!")
}
```

For full lifecycle testing (registration, enable/disable, automatic activity cleanup, and action routing), use `PluginTestHarness`:

```swift
let harness = PluginTestHarness()
try await harness.load(plugin)
try await harness.send(actionID: "toggle", to: plugin.manifest.id)
await harness.tearDown()
```

## Running Tests

```bash
swift test
```
