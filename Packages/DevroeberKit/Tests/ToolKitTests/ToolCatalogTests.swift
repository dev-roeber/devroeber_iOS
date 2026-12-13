import Foundation
import Testing
@testable import Core
@testable import ToolKit

/// Stand von services/dashboard/tools.json (Toolbox, 2026-12-12).
let sampleToolsJSON = #"{"ok": true, "tools": [{"name": "KI-Chat", "icon": "💬", "url": "https://chat.devroeber.de/", "scope": "public", "external": true, "vendor": "Open WebUI"}, {"name": "Diktat", "icon": "🎙️", "url": "https://devroeber.de/diktat/", "scope": "public"}, {"name": "ytdl", "icon": "⬇", "url": "https://devroeber.de/ytdl/", "scope": "public"}, {"name": "Foto/Video-Upscaler", "icon": "⇱", "url": "https://devroeber.de/upscaler/", "scope": "public"}, {"name": "Dawarich", "icon": "🗺️", "url": "https://dawarich.devroeber.de/", "scope": "public", "roles": ["user", "admin"], "external": true, "vendor": "Dawarich"}, {"name": "Shadowbroker", "icon": "🛰️", "url": "https://devroeber.tail71a8bc.ts.net:8453/", "scope": "tailnet", "roles": ["admin"], "external": true, "vendor": "Shadowbroker"}, {"name": "n8n", "icon": "🔀", "url": "http://100.113.100.41:5678/", "scope": "tailnet", "admin_only": true, "external": true, "vendor": "n8n"}, {"name": "Firefox Cookie-Browser", "icon": "🦊", "url": "https://devroeber.tail71a8bc.ts.net/firefox/viewer/", "scope": "tailnet", "admin_only": true}, {"name": "Browser Runner", "icon": "🧪", "url": "https://devroeber.tail71a8bc.ts.net:8454/", "scope": "tailnet", "roles": ["admin"]}, {"name": "PhoneBox", "icon": "📱", "url": "https://devroeber.tail71a8bc.ts.net:8457/", "scope": "tailnet", "roles": ["admin"]}, {"name": "Server Monitor", "icon": "▥", "url": "https://devroeber.tail71a8bc.ts.net:8452/server/", "scope": "tailnet", "roles": ["admin"]}, {"name": "Filesharing", "icon": "📤", "url": "https://devroeber.de/filesharing/", "scope": "public", "roles": ["user", "admin"]}, {"name": "Windows-VM", "icon": "🪟", "url": "http://100.113.100.41:8006/", "scope": "tailnet", "roles": ["admin"]}]}"#

@Suite struct ToolCatalogTests {
    func sampleTools() throws -> [RemoteTool] {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(ToolsResponse.self, from: Data(sampleToolsJSON.utf8)).tools
    }

    @Test func mapsAllKnownTools() throws {
        let descriptors = ToolCatalog.descriptors(from: try sampleTools())
        #expect(descriptors.count == 13)
        #expect(!descriptors.contains { $0.symbol == "square.dashed" })
    }

    @Test func priorityToolsComeFirstInSebastiansOrder() throws {
        let ids = ToolCatalog.descriptors(from: try sampleTools()).map(\.id)
        #expect(Array(ids.prefix(8)) == ["filesharing", "ytdl", "upscaler", "diktat", "dawarich", "server-monitor", "windows-vm", "firefox"])
    }

    @Test func tailnetScopeAndAddress() throws {
        let monitor = try #require(ToolCatalog.descriptors(from: try sampleTools()).first { $0.id == "server-monitor" })
        #expect(monitor.scope == .tailnet)
        #expect(monitor.displayAddress == "devroeber.tail71a8bc.ts.net:8452/server")
    }

    @Test func unknownToolGetsFallbackMetadata() throws {
        let descriptor = try #require(ToolCatalog.descriptor(for: RemoteTool(name: "Neues Tool 2", url: "https://devroeber.de/neu/")))
        #expect(descriptor.id == "neues-tool-2")
        #expect(descriptor.tier == .later)
        #expect(descriptor.symbol == "square.dashed")
    }
}

@Suite struct ToolWiringTests {
    @Test func everyCatalogToolHasWiring() {
        for entry in ToolCatalog.entries {
            #expect(ToolWiring.byToolID[entry.id] != nil, "Verdrahtung fehlt: \(entry.id)")
        }
    }

    @Test func pathsStartOnDevice() {
        for (id, wiring) in ToolWiring.byToolID {
            #expect(wiring.path.first?.zone == .device, "\(id)")
            #expect(wiring.path.count >= 3, "\(id)")
        }
    }

    @Test func windowsVMIsAdminOnly() throws {
        let tools = try ToolCatalogTests().sampleTools()
        let descriptors = ToolCatalog.descriptors(from: tools)
        let vm = try #require(descriptors.first { $0.id == "windows-vm" })
        #expect(vm.adminOnly)
        #expect(vm.part == "U9")
        #expect(vm.group == .remote)
        let ytdl = try #require(descriptors.first { $0.id == "ytdl" })
        #expect(!ytdl.adminOnly)
        #expect(ytdl.group == .media)
    }

    @Test func healthNamesFindTheirPart() {
        #expect(ToolCatalog.entry(forName: "Upscaler")?.id == "upscaler")
        #expect(ToolCatalog.entry(forName: "Server Monitor")?.id == "server-monitor")
        #expect(ToolCatalog.entry(forName: "Windows-VM").flatMap { ToolWiring.byToolID[$0.id] }?.part == "U9")
        #expect(ToolCatalog.entry(forName: "Unbekannt") == nil)
    }
}
