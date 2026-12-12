import Foundation
import Core

public enum ToolScope: String, Sendable, Hashable {
    /// Über devroeber.de öffentlich erreichbar (mit Login).
    case `public`
    /// Nur im Tailnet erreichbar – auf dem iPhone muss Tailscale aktiv sein.
    case tailnet
}

public enum ToolTier: Int, Sendable, Hashable, Comparable {
    case priority = 0
    case later = 1

    public static func < (lhs: ToolTier, rhs: ToolTier) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// App-interne Beschreibung eines Tools: Server-Eintrag plus App-Metadaten aus dem Katalog.
public struct ToolDescriptor: Identifiable, Sendable, Hashable {
    /// Stabiler Schlüssel, z. B. `filesharing`, `windows-vm`. Daran hängen sich native Module.
    public var id: String
    public var title: String
    /// SF-Symbol-Name.
    public var symbol: String
    public var url: URL
    public var scope: ToolScope
    public var tier: ToolTier
    public var order: Int
    public var vendor: String?
    public var isExternal: Bool
    /// Name, unter dem `/api/tools/health` das Tool führt.
    public var healthName: String
    /// Bauteil, Gruppe, Port und Signalweg (nil bei unbekannten Tools).
    public var wiring: ToolWiring?
    /// Nur für Admins (Server-Rollen oder Verdrahtung).
    public var adminOnly: Bool

    public init(id: String, title: String, symbol: String, url: URL, scope: ToolScope, tier: ToolTier,
                order: Int, vendor: String? = nil, isExternal: Bool = false, healthName: String? = nil,
                wiring: ToolWiring? = nil, adminOnly: Bool = false) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.url = url
        self.scope = scope
        self.tier = tier
        self.order = order
        self.vendor = vendor
        self.isExternal = isExternal
        self.healthName = healthName ?? title
        self.wiring = wiring
        self.adminOnly = adminOnly || (wiring?.adminOnly ?? false)
    }

    /// Bauteil-Kennung für die Anzeige, `U?` bei unbekannten Tools.
    public var part: String { wiring?.part ?? "U?" }
    public var group: ToolGroup { wiring?.group ?? .other }

    /// Kurzform der Adresse für die Anzeige, z. B. `devroeber.de/ytdl`.
    public var displayAddress: String {
        let host = url.host ?? ""
        let port = url.port.map { ":\($0)" } ?? ""
        let path = url.path == "/" ? "" : url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return path.isEmpty ? host + port : "\(host)\(port)/\(path)"
    }
}
