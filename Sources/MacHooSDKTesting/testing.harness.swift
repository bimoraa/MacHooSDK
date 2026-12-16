import Foundation
import MacHooSDK

/// Test harness pairing `MacHooRegistry` with a shared `InMemoryStorageVault` and outbound action recording.
@MainActor
public final class PluginTestHarness {

    /// Underlying registry under test.
    public let registry: MacHooRegistry

    /// Shared in-memory vault partitioned by plugin identifier.
    public let storageVault: InMemoryStorageVault

    /// Chronological list of outbound actions dispatched by plugins to the host.
    public var receivedOutboundActions: [PluginAction] {

        actionBox.actions

    }

    private let actionBox: ActionBox

    /// Creates a plugin test harness.
    public init(environment: HostEnvironmentInfo = .default) {

        let vault = InMemoryStorageVault()
        let box   = ActionBox()

        self.storageVault = vault
        self.actionBox    = box
        self.registry     = MacHooRegistry(
            environment: environment,
            storageFactory: { vault.storage(for: $0) },
            onOutboundAction: { action in
                box.actions.append(action)
            }
        )

    }

    /// Registers and immediately enables `plugin`, returning its validated manifest.
    @discardableResult
    public func load(_ plugin: any MacHooPlugin) async throws -> PluginManifest {

        try registry.register(plugin)
        try await registry.enable(pluginID: plugin.manifest.id)

        return plugin.manifest

    }

    /// Sends an action directly to an active plugin in the harness.
    public func send(
        actionID: String,
        to pluginID: String,
        activityID: String? = nil,
        parameters: [String: String] = [:]
    ) async throws {

        let action = PluginAction(
            pluginID: pluginID,
            actionID: actionID,
            activityID: activityID,
            parameters: parameters
        )
        try await registry.sendAction(action)

    }

    /// Tears down all loaded plugins and clears recorded outbound actions.
    public func tearDown() async {

        await registry.tearDownAll()
        actionBox.actions.removeAll()

    }

}

@MainActor
private final class ActionBox {

    var actions: [PluginAction] = []

}
