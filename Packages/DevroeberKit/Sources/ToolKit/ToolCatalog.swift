import Foundation
import Core

/// App-seitige Metadaten je bekanntem Tool: Symbol, Priorität, Reihenfolge.
/// Der Server (`/api/tools`) bestimmt, WELCHE Tools es gibt; der Katalog nur, wie sie aussehen.
/// Unbekannte Tools erscheinen automatisch unter „Weitere“ mit generischem Symbol.
public enum ToolCatalog {
    public struct Entry: Sendable {
        public var id: String
        public var symbol: String
        public var tier: ToolTier
        public var order: Int
        /// Treffer, wenn eines der Stichworte in Name oder URL vorkommt (klein geschrieben).
        public var keywords: [String]
    }

    /// Reihenfolge = Priorität laut Sebastian (2026-12-12).
    public static let entries: [Entry] = [
        Entry(id: "filesharing", symbol: "arrow.up.arrow.down.square", tier: .priority, order: 0, keywords: ["filesharing"]),
        Entry(id: "ytdl", symbol: "arrow.down.circle", tier: .priority, order: 1, keywords: ["ytdl"]),
        Entry(id: "upscaler", symbol: "wand.and.stars", tier: .priority, order: 2, keywords: ["upscaler"]),
        Entry(id: "diktat", symbol: "waveform", tier: .priority, order: 3, keywords: ["diktat"]),
        Entry(id: "dawarich", symbol: "map", tier: .priority, order: 4, keywords: ["dawarich"]),
        Entry(id: "server-monitor", symbol: "gauge.with.dots.needle.67percent", tier: .priority, order: 5, keywords: ["server monitor", ":8452"]),
        Entry(id: "windows-vm", symbol: "pc", tier: .priority, order: 6, keywords: ["windows"]),
        Entry(id: "firefox", symbol: "globe", tier: .priority, order: 7, keywords: ["firefox"]),
        Entry(id: "ki-chat", symbol: "bubble.left.and.text.bubble.right", tier: .later, order: 10, keywords: ["ki-chat", "chat.devroeber"]),
        Entry(id: "n8n", symbol: "point.3.connected.trianglepath.dotted", tier: .later, order: 11, keywords: ["n8n"]),
        Entry(id: "shadowbroker", symbol: "antenna.radiowaves.left.and.right", tier: .later, order: 12, keywords: ["shadowbroker"]),
        Entry(id: "phonebox", symbol: "iphone", tier: .later, order: 13, keywords: ["phonebox"]),
        Entry(id: "browser-runner", symbol: "testtube.2", tier: .later, order: 14, keywords: ["browser runner"]),
    ]

    public static func entry(for tool: RemoteTool) -> Entry? {
        let haystack = "\(tool.name) \(tool.url)".lowercased()
        return entries.first { entry in entry.keywords.contains { haystack.contains($0) } }
    }

    /// Treffer nur über den Namen, z. B. für Einträge aus `/api/tools/health` (dort fehlt die URL).
    public static func entry(forName name: String) -> Entry? {
        let haystack = name.lowercased()
        return entries.first { entry in entry.keywords.contains { haystack.contains($0) } }
            ?? entries.first { $0.id == slug(name) }
    }

    public static func descriptor(for tool: RemoteTool) -> ToolDescriptor? {
        guard let url = URL(string: tool.url), url.scheme != nil else { return nil }
        let entry = entry(for: tool)
        return ToolDescriptor(
            id: entry?.id ?? slug(tool.name),
            title: tool.name,
            symbol: entry?.symbol ?? "square.dashed",
            url: url,
            scope: tool.scope == "tailnet" ? .tailnet : .public,
            tier: entry?.tier ?? .later,
            order: entry?.order ?? 999,
            vendor: tool.vendor,
            isExternal: tool.external ?? false,
            healthName: tool.name,
            wiring: entry.flatMap { ToolWiring.byToolID[$0.id] },
            adminOnly: (tool.adminOnly ?? false) || tool.roles == ["admin"]
        )
    }

    /// Server-Liste → sortierte Descriptoren (Priorität zuerst, dann Katalog-Reihenfolge, dann Name).
    public static func descriptors(from tools: [RemoteTool]) -> [ToolDescriptor] {
        tools.compactMap(descriptor(for:)).sorted {
            ($0.tier, $0.order, $0.title.lowercased()) < ($1.tier, $1.order, $1.title.lowercased())
        }
    }

    static func slug(_ name: String) -> String {
        var result = ""
        var pendingDash = false
        for character in name.lowercased() {
            if character.isLetter || character.isNumber {
                if pendingDash && !result.isEmpty { result.append("-") }
                result.append(character)
                pendingDash = false
            } else {
                pendingDash = true
            }
        }
        return result.isEmpty ? "tool" : result
    }
}
