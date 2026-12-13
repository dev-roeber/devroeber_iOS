import Foundation

public enum UserRole: String, Codable, Sendable, Hashable {
    case user
    case admin

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = UserRole(rawValue: raw) ?? .user
    }
}

/// Angemeldeter Nutzer laut `/api/auth/login` bzw. `/api/auth/me`.
public struct UserSession: Codable, Sendable, Hashable {
    public var username: String
    public var role: UserRole

    public init(username: String, role: UserRole) {
        self.username = username
        self.role = role
    }

    public var isAdmin: Bool { role == .admin }
}

/// Ein Eintrag aus `GET /api/tools` (Dashboard `tools.json`, rollengefiltert).
public struct RemoteTool: Codable, Sendable, Hashable {
    public var name: String
    public var icon: String?
    public var url: String
    public var scope: String?
    public var external: Bool?
    public var vendor: String?
    public var roles: [String]?
    public var adminOnly: Bool?

    public init(name: String, icon: String? = nil, url: String, scope: String? = nil,
                external: Bool? = nil, vendor: String? = nil, roles: [String]? = nil, adminOnly: Bool? = nil) {
        self.name = name
        self.icon = icon
        self.url = url
        self.scope = scope
        self.external = external
        self.vendor = vendor
        self.roles = roles
        self.adminOnly = adminOnly
    }
}

/// Ein Eintrag aus `GET /api/tools/health`.
public struct ToolHealth: Codable, Sendable, Hashable {
    public enum Level: String, Sendable {
        case online, degraded, offline, unknown
    }

    public var name: String
    public var label: String?
    public var ok: Bool?
    public var state: String?
    public var httpStatus: Int?
    public var latencyMs: Double?
    public var detail: String?
    /// `true`, wenn das Dashboard Starten/Beenden/Neu starten für dieses Tool kennt (`TOOL_CONTROL`).
    public var controllable: Bool?

    public init(name: String, label: String? = nil, ok: Bool? = nil, state: String? = nil,
                httpStatus: Int? = nil, latencyMs: Double? = nil, detail: String? = nil, controllable: Bool? = nil) {
        self.name = name
        self.label = label
        self.ok = ok
        self.state = state
        self.httpStatus = httpStatus
        self.latencyMs = latencyMs
        self.detail = detail
        self.controllable = controllable
    }

    /// Vom Dashboard gemeldet: bewusst beendet (kein Fehler).
    public var isStopped: Bool { state == "stopped" }

    public var level: Level {
        // Bewusst beendete Tools meldet das Dashboard mit ok=true; sie sind weder online noch gestört.
        if isStopped { return .unknown }
        if let state, let level = Level(rawValue: state) { return level }
        switch ok {
        case true?: return .online
        case false?: return .offline
        case nil: return .unknown
        }
    }
}

public struct ToolsResponse: Decodable, Sendable {
    public var tools: [RemoteTool]
}

public struct ToolHealthResponse: Decodable, Sendable {
    public var ok: Bool?
    public var tools: [ToolHealth]
    public var timestamp: Double?
    /// Seit 2026-12-13: Anmeldeprüfungen (forward_auth) der letzten Minuten; fehlt bei älterem Server.
    public var traffic: ForwardAuthTraffic?
}

/// Durchsatz laut Dashboard: zählt jede forward_auth-Prüfung, die Caddy vor einem
/// Dienst stellt (Diktat, Upscaler, ytdl, Filesharing, Receiver, KI-Chat, …).
/// Kein Gesamt-Durchsatz aller Caddy-Anfragen: Tools ohne forward_auth fehlen.
public struct ForwardAuthTraffic: Decodable, Sendable, Equatable {
    public var source: String?
    public var windowSeconds: Int
    public var requests: Int
    public var allowed: Int
    public var redirected: Int
    public var denied: Int
    public var perMinute: Double
    public var apps: [String: Int]?

    public init(windowSeconds: Int, requests: Int, allowed: Int, redirected: Int, denied: Int,
                perMinute: Double, apps: [String: Int]? = nil) {
        self.source = "forward_auth"
        self.windowSeconds = windowSeconds
        self.requests = requests
        self.allowed = allowed
        self.redirected = redirected
        self.denied = denied
        self.perMinute = perMinute
        self.apps = apps
    }

    /// z. B. „12,4/min · 5 min“.
    public var rateLabel: String {
        let rate = perMinute.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "de_DE")))
        return "\(rate)/min · \(max(windowSeconds / 60, 1)) min"
    }
}

public struct OKResponse: Decodable, Sendable {
    public var ok: Bool?
}

struct LoginRequestBody: Encodable, Sendable {
    var username: String
    var password: String
}

struct ErrorBody: Decodable {
    var detail: String?
}

/// Steueraktion für `/api/tools/control`.
public enum ToolAction: String, Sendable, CaseIterable {
    case start, stop, restart

    public var label: String {
        switch self {
        case .start: "Starten"
        case .stop: "Beenden"
        case .restart: "Neu starten"
        }
    }

    public var symbol: String {
        switch self {
        case .start: "play.fill"
        case .stop: "stop.fill"
        case .restart: "arrow.clockwise"
        }
    }
}

struct ToolControlBody: Encodable, Sendable {
    var tool: String
    var action: String
}

public struct ToolControlResponse: Decodable, Sendable {
    public var ok: Bool?
    public var state: String?
}
