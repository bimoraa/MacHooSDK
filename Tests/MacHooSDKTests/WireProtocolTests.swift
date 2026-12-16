import Foundation
import MacHooSDK
import Testing

@Suite("Out-of-Process IPC Wire Protocol & URL Routes")
struct WireProtocolTests {
    @Test("MacHooProtocolVersion parses strings and evaluates compatibility rules")
    func protocolVersionCompatibility() {
        let host = MacHooProtocolVersion(major: 1, minor: 2, patch: 0)

        #expect(MacHooProtocolVersion("1.0.0")?.isCompatible(with: host) == true)
        #expect(MacHooProtocolVersion("1.2.9")?.isCompatible(with: host) == true)
        #expect(MacHooProtocolVersion("1.3.0")?.isCompatible(with: host) == false)
        #expect(MacHooProtocolVersion("2.0.0")?.isCompatible(with: host) == false)
        #expect(MacHooProtocolVersion("0.9.0")?.isCompatible(with: host) == false)

        #expect(MacHooProtocolVersion("01.0.0") == nil)
        #expect(MacHooProtocolVersion("1.0") == nil)
        #expect(MacHooProtocolVersion("invalid") == nil)
        #expect(MacHooProtocolVersion(major: 1, minor: 0, patch: 0) < host)
    }

    @Test("All wire message payload types round-trip cleanly as tagged JSON and NDJSON")
    func wireMessagesRoundTrip() throws {
        let codec = MacHooWireCodec(hostVersion: .current)
        let fixedDate = Date(timeIntervalSince1970: 1_760_000_000)

        let activity = NotchActivity(
            id: "build",
            pluginID: "dev.example.ci",
            priority: .high,
            style: .live,
            state: .active,
            cameraSafeLayout: .belowCamera,
            content: NotchContent(
                title: "Building App",
                subtitle: "Step 3 of 5",
                symbolName: "hammer",
                badgeText: "60%",
                progress: 0.6,
                accentHex: "#0A84FF",
                actions: [NotchContentAction(id: "cancel", title: "Cancel", role: .destructive)]
            ),
            metadata: ["branch": "main"],
            updatedAt: fixedDate
        )
        let upsertPayload = try ActivityUpsertPayload(activity: activity)

        let messages: [MacHooWireMessage] = [
            MacHooWireMessage(
                requestID: "req-1",
                sentAt: fixedDate,
                payload: .handshake(
                    HandshakePayload(
                        pluginID: "dev.example.ci",
                        clientName: "ci-helper",
                        clientVersion: "0.2.0",
                        requestedPermissions: [.ipc, .notifications]
                    )
                )
            ),
            MacHooWireMessage(
                requestID: "req-2",
                sentAt: fixedDate,
                payload: .activityUpsert(upsertPayload)
            ),
            MacHooWireMessage(
                requestID: "req-3",
                sentAt: fixedDate,
                payload: .activityDismiss(ActivityDismissPayload(pluginID: "dev.example.ci", activityID: "build"))
            ),
            MacHooWireMessage(
                requestID: "req-4",
                sentAt: fixedDate,
                payload: .pluginAction(
                    PluginActionPayload(
                        pluginID: "dev.example.ci",
                        actionID: "cancel",
                        activityID: "build",
                        parameters: ["force": "true"]
                    )
                )
            ),
            MacHooWireMessage(
                requestID: "req-5",
                sentAt: fixedDate,
                payload: .ack(WireAckPayload(inReplyTo: "req-2", accepted: true, message: "ok"))
            ),
            MacHooWireMessage(
                requestID: "req-6",
                sentAt: fixedDate,
                payload: .error(WireErrorPayload(inReplyTo: "req-4", code: .notFound, message: "No active build"))
            ),
        ]

        for message in messages {
            try message.validate()
            let line = try codec.encodeLine(message)
            #expect(line.last == 0x0A)
            let decoded = try codec.decode(line)
            #expect(decoded == message)
        }

        // Verify flat, cross-language JSON structure for external helpers.
        let jsonString = try #require(String(data: try codec.encode(messages[1]), encoding: .utf8))
        #expect(jsonString.contains("\"type\":\"activity.upsert\""))
        #expect(jsonString.contains("\"protocolVersion\":\"1.0.0\""))

        let reconstructed = try upsertPayload.makeActivity(updatedAt: fixedDate)
        #expect(reconstructed.qualifiedID == "dev.example.ci.build")
        #expect(reconstructed.content == activity.content)
        #expect(reconstructed.cameraSafeLayout == .belowCamera)
    }

    @Test("Incompatible wire protocol version is rejected during decoding")
    func incompatibleWireVersionRejected() throws {
        let futureCodec = MacHooWireCodec(hostVersion: MacHooProtocolVersion(major: 2, minor: 0, patch: 0))
        let hostCodec = MacHooWireCodec(hostVersion: MacHooProtocolVersion(major: 1, minor: 0, patch: 0))

        let futureMessage = MacHooWireMessage(
            protocolVersion: MacHooProtocolVersion(major: 2, minor: 0, patch: 0),
            requestID: "future-1",
            sentAt: Date(timeIntervalSince1970: 1_760_000_000),
            payload: .activityDismiss(ActivityDismissPayload(pluginID: "dev.example.cli"))
        )

        let data = try futureCodec.encode(futureMessage)

        #expect(
            throws: MacHooError.unsupportedProtocolVersion(
                received: MacHooProtocolVersion(major: 2, minor: 0, patch: 0),
                supported: MacHooProtocolVersion(major: 1, minor: 0, patch: 0)
            )
        ) {
            _ = try hostCodec.decode(data)
        }

        // Opting out of version check allows diagnostic inspection.
        let inspected = try hostCodec.decode(data, validateVersion: false)
        #expect(inspected.requestID == "future-1")
    }

    @Test("MacHooURLRoute builds and parses action and dismiss URLs cleanly")
    func urlRouteRoundTrip() throws {
        let actionRoute = MacHooURLRoute.action(
            PluginAction(
                pluginID: "dev.machoo.example.pomodoro",
                actionID: "setDuration",
                activityID: "session",
                parameters: ["minutes": "45"]
            )
        )

        let url = try actionRoute.makeURL()
        #expect(url.scheme == "machoo")
        #expect(try MacHooURLRoute.parse(url) == actionRoute)

        let customDismiss = MacHooURLRoute.dismiss(
            ActivityDismissPayload(pluginID: "dev.machoo.example.pomodoro", activityID: "session")
        )
        let customURL = try customDismiss.makeURL(scheme: "customhost")
        #expect(try MacHooURLRoute.parse(customURL, expectedScheme: "customhost") == customDismiss)

        #expect(throws: MacHooError.self) {
            _ = try MacHooURLRoute.parse(customURL, expectedScheme: "machoo")
        }

        let reservedParamRoute = MacHooURLRoute.action(
            PluginAction(
                pluginID: "dev.machoo.example.pomodoro",
                actionID: "toggle",
                parameters: ["activity": "conflict"]
            )
        )
        #expect(throws: MacHooError.self) {
            _ = try reservedParamRoute.makeURL()
        }
    }

    @Test("External client JSON payload matches documented wire schema")
    func externalClientJSONDecodesAndValidates() throws {
        let json = """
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
        """

        let codec = MacHooWireCodec()
        let message = try codec.decode(Data(json.utf8))
        try message.validate()

        guard case .activityUpsert(let upsert) = message.payload else {
            Issue.record("Expected activity.upsert payload.")
            return
        }
        let activity = try upsert.makeActivity()
        #expect(activity.priority == .high)
        #expect(activity.cameraSafeLayout == .belowCamera)
        #expect(activity.content?.progress == 0.6)
    }
}
