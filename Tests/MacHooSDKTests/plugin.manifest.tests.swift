import Foundation
import MacHooSDK
import Testing

@Suite("PluginManifest & Capabilities")
struct PluginManifestTests {

    @Test("Valid manifest passes validation and round-trips through JSON")
    func validManifestRoundTrip() throws {

        let manifest = PluginManifest(
            id: "dev.example.focus-timer",
            name: "Focus Timer",
            version: "1.2.3-beta.1+42",
            summary: "Minimal focus countdown for the notch.",
            author: "Example Org",
            homepageURL: URL(string: "https://example.com/focus-timer"),
            category: .productivity,
            symbolName: "timer",
            minimumSDKVersion: "0.1.0",
            requiredPermissions: [.shortcuts, .notifications],
            keywords: ["pomodoro", "countdown"]
        )

        try manifest.validate()

        let data    = try JSONEncoder().encode(manifest)
        let decoded = try JSONDecoder().decode(PluginManifest.self, from: data)

        #expect(decoded == manifest)
        #expect(manifest.matches(searchQuery: ""))
        #expect(manifest.matches(searchQuery: "pomodoro"))
        #expect(manifest.matches(searchQuery: "Productivity"))
        #expect(!manifest.matches(searchQuery: "spotify"))

    }

    @Test(
        "Malformed plugin identifiers are rejected",
        arguments: [
            "",
            "single",
            "Com.Example.Upper",
            ".leading.dot",
            "trailing.dot.",
            "double..dot",
            "com.example.bad-hyphen-",
            "com.example.with space",
            "com.example.with/slash",
            String(repeating: "a.", count: 65) + "b"
        ]
    )
    func invalidPluginIDsRejected(badID: String) {

        let manifest = PluginManifest(
            id: badID,
            name: "Demo",
            version: "1.0.0",
            summary: "Demo plugin."
        )

        #expect(throws: MacHooError.self) {
            try manifest.validate()
        }

    }

    @Test(
        "Malformed semantic versions are rejected",
        arguments: ["", "1", "1.0", "v1.0.0", "01.0.0", "1.0.0-", "1.0.0+", "1.a.0", "1.0.0-beta 1", "1.0.0+build 1"]
    )
    func invalidVersionsRejected(badVersion: String) {

        let manifest = PluginManifest(
            id: "com.example.demo",
            name: "Demo",
            version: badVersion,
            summary: "Demo plugin."
        )

        #expect(throws: MacHooError.self) {
            try manifest.validate()
        }

    }

    @Test("Empty display metadata is rejected")
    func emptyMetadataRejected() {

        let emptyName    = PluginManifest(id: "com.example.a", name: "   ", version: "1.0.0", summary: "Summary")
        let emptySummary = PluginManifest(id: "com.example.b", name: "Name", version: "1.0.0", summary: "")
        let emptySymbol  = PluginManifest(
            id: "com.example.c",
            name: "Name",
            version: "1.0.0",
            summary: "Summary",
            symbolName: "  "
        )

        #expect(throws: MacHooError.self) { try emptyName.validate() }
        #expect(throws: MacHooError.self) { try emptySummary.validate() }
        #expect(throws: MacHooError.self) { try emptySymbol.validate() }

    }

    @Test("ShortcutDescriptor formats macOS modifier symbols and encodes modifiers as readable JSON")
    func shortcutFormattingAndCodable() throws {

        let shortcut = ShortcutDescriptor(
            id: "quick-open",
            title: "Quick Open",
            key: "space",
            modifiers: [.command, .control, .shift, .option]
        )

        #expect(shortcut.displayString == "⌃⌥⇧⌘Space")

        let data       = try JSONEncoder().encode(shortcut)
        let jsonString = try #require(String(data: data, encoding: .utf8))
        let decoded    = try JSONDecoder().decode(ShortcutDescriptor.self, from: data)

        #expect(jsonString.contains("\"control\""))
        #expect(jsonString.contains("\"command\""))
        #expect(decoded == shortcut)

    }

    @Test("Minimal plugin compiles and uses default empty optional capabilities")
    @MainActor
    func minimalPluginDefaults() async throws {

        struct MinimalPlugin: MacHooPlugin {

            let manifest = PluginManifest(
                id: "dev.example.minimal",
                name: "Minimal",
                version: "1.0.0",
                summary: "Zero-boilerplate plugin."
            )

        }

        let plugin = MinimalPlugin()
        try plugin.manifest.validate()

        #expect(plugin.commands.isEmpty)
        #expect(plugin.shortcuts.isEmpty)
        #expect(plugin.settingsPage == nil)
        #expect(plugin.manifest.symbolName == PluginCategory.utilities.defaultSymbolName)

    }

}
