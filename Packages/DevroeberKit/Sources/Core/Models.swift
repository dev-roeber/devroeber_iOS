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

    public init(name: String, label: String? = nil, ok: Bool? = nil, state: String? = nil,
                httpStatus: Int? = nil, latencyMs: Double? = nil, detail: String? = nil) {
        self.name = name
        self.label = label
        self.ok = ok
        self.state = state
        self.httpStatus = httpStatus
        self.latencyMs = latencyMs
        self.detail = detail
    }

    public var level: Level {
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
