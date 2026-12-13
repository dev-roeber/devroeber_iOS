import Foundation

public enum HTTPMethod: String, Sendable {
    case get = "GET", post = "POST", put = "PUT", patch = "PATCH", delete = "DELETE"
}

/// Beschreibt einen API-Aufruf samt Antworttyp. Neue Tool-Module definieren ihre eigenen Endpoints.
public struct Endpoint<Response: Decodable & Sendable>: Sendable {
    public var method: HTTPMethod
    public var path: String
    public var body: Data?
    /// Bei `true` wird nach einer 401 still neu angemeldet und einmal wiederholt.
    public var requiresAuth: Bool
    /// Content-Type bei Requests mit Body. Standard JSON (verlangt die Same-Origin-Prüfung des Hubs);
    /// Binärdaten (z. B. Upload-Chunks) mit `application/octet-stream`.
    public var contentType: String
    /// Zusätzliche Header (z. B. `Content-Range` bei Upscaler-Uploads).
    public var headers: [String: String]

    public init(_ method: HTTPMethod, _ path: String, body: Data? = nil, requiresAuth: Bool = true,
                contentType: String = "application/json", headers: [String: String] = [:]) {
        self.method = method
        self.path = path
        self.body = body
        self.requiresAuth = requiresAuth
        self.contentType = contentType
        self.headers = headers
    }

    public static func json<Body: Encodable>(_ method: HTTPMethod, _ path: String, body: Body,
                                             requiresAuth: Bool = true) throws -> Endpoint {
        Endpoint(method, path, body: try JSONEncoder().encode(body), requiresAuth: requiresAuth)
    }
}

/// Bekannte Hub-Endpunkte (Dashboard).
public enum HubAPI {
    public static let me = Endpoint<UserSession>(.get, "/api/auth/me")
    public static let tools = Endpoint<ToolsResponse>(.get, "/api/tools")
    public static let toolHealth = Endpoint<ToolHealthResponse>(.get, "/api/tools/health")
    /// Start/Stopp/Neustart eines Tools (nur Admin). `tool` ist der Kachelname aus `/api/tools`.
    /// Der Dienst verlangt JSON als Content-Type und lehnt fremde Origins ab; native Requests senden keinen.
    public static func control(tool: String, action: ToolAction) throws -> Endpoint<ToolControlResponse> {
        try .json(.post, "/api/tools/control", body: ToolControlBody(tool: tool, action: action.rawValue))
    }
    public static let logout = Endpoint<OKResponse>(.post, "/api/auth/logout", requiresAuth: false)
}
