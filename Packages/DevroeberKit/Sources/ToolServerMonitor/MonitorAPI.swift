import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Core

/// Server-Monitor-API (Dienst `services/server-monitor`, nur über Tailscale Serve
/// `https://devroeber.example.ts.net:8452/server/`). Verlangt Admin-Session und Tailscale-Identität.
///
/// Das Session-Cookie `ytdl_session` setzt der Hub für `devroeber.de`; auf dem Tailnet-Host schickt es
/// iOS deshalb nicht von selbst mit. Der Dienst nutzt aber dieselbe Sitzungsdatenbank wie der Hub,
/// daher setzt die App den Cookie-Header für diese Anfragen selbst (gleiche Sitzung, kein neues Login).
public enum MonitorAPI {
    public struct Summary: Decodable, Sendable, Hashable {
        public struct CPU: Decodable, Sendable, Hashable {
            public var percent: Double
            public var cores: Int?
            public var perCore: [Double]?
            public var frequencyMhz: Double?
            public var temperatureC: Double?
        }
        public struct Load: Decodable, Sendable, Hashable {
            public var one: Double
            public var five: Double
            public var fifteen: Double
            enum CodingKeys: String, CodingKey { case one = "1m", five = "5m", fifteen = "15m" }
        }
        public struct Memory: Decodable, Sendable, Hashable {
            public var total: Double
            public var available: Double
            public var used: Double
            public var percent: Double
            public var swapTotal: Double?
            public var swapUsed: Double?
        }
        public struct Network: Decodable, Sendable, Hashable {
            public var rxBytes: Double
            public var txBytes: Double
        }
        public struct DiskIO: Decodable, Sendable, Hashable {
            public var readBytes: Double
            public var writeBytes: Double
        }
        public struct Mount: Decodable, Sendable, Hashable, Identifiable {
            public var mountpoint: String
            public var device: String?
            public var filesystem: String?
            public var total: Double
            public var used: Double
            public var free: Double
            public var percent: Double
            public var id: String { mountpoint }
        }

        public var host: String?
        public var platform: String?
        public var kernel: String?
        public var uptimeSeconds: Double?
        public var cpu: CPU
        public var load: Load
        public var memory: Memory
        public var network: Network?
        public var diskIo: DiskIO?
        public var mounts: [Mount]?
    }

    public struct Process: Decodable, Sendable, Hashable, Identifiable {
        public var pid: Int
        public var user: String?
        public var name: String
        public var command: String?
        public var status: String?
        public var cpuPercent: Double
        public var memoryPercent: Double
        public var id: Int { pid }
    }

    public struct Service: Decodable, Sendable, Hashable, Identifiable {
        public var unit: String
        public var load: String?
        public var active: String
        public var sub: String?
        public var description: String?
        public var id: String { unit }
        public var isFailed: Bool { active == "failed" }
        public var isActive: Bool { active == "active" }
    }

    public struct Interface: Decodable, Sendable, Hashable, Identifiable {
        public var name: String
        public var up: Bool
        public var speedMbps: Double?
        public var addresses: [String]?
        public var rxBytes: Double
        public var txBytes: Double
        public var errors: Double?
        public var drops: Double?
        public var id: String { name }
    }

    /// Ein Container aus `podman ps -a --format json` (Felder wie von Podman geliefert).
    public struct Container: Decodable, Sendable, Hashable, Identifiable {
        public var id: String
        public var names: [String]
        public var image: String?
        public var state: String?
        public var status: String?

        enum CodingKeys: String, CodingKey { case id = "Id", names = "Names", image = "Image", state = "State", status = "Status" }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
            names = (try? c.decode([String].self, forKey: .names)) ?? []
            image = try? c.decodeIfPresent(String.self, forKey: .image)
            state = try? c.decodeIfPresent(String.self, forKey: .state)
            status = try? c.decodeIfPresent(String.self, forKey: .status)
        }

        public var name: String { names.first ?? String(id.prefix(12)) }
        public var isRunning: Bool { state == "running" }
    }

    struct ProcessesResponse: Decodable, Sendable { var processes: [Process]; var total: Int? }
    struct ServicesResponse: Decodable, Sendable { var services: [Service] }
    struct InterfacesResponse: Decodable, Sendable { var interfaces: [Interface] }
    struct ContainersResponse: Decodable, Sendable { var containers: [Container] }

    /// Basis `https://host:port/server/api/v1` aus der Tool-Adresse (`/api/tools`).
    public static func base(from toolURL: URL) -> URL {
        var components = URLComponents()
        components.scheme = toolURL.scheme ?? "https"
        components.host = toolURL.host
        components.port = toolURL.port
        components.path = "/server/api/v1"
        return components.url!
    }

    /// `base` + relativer Pfad, optional mit bereits kodierter Query (`processes?limit=40`).
    public static func url(base: URL, path: String) -> URL {
        var components = URLComponents(url: base, resolvingAgainstBaseURL: false)!
        let parts = path.split(separator: "?", maxSplits: 1)
        components.path += "/" + String(parts[0])
        components.percentEncodedQuery = parts.count > 1 ? String(parts[1]) : nil
        return components.url!
    }

    public static func cookieHeader(sessionID: String) -> String { "ytdl_session=\(sessionID)" }
}

/// HTTP-Zugriff auf den Server Monitor mit dem Hub-Session-Cookie.
public struct MonitorClient: Sendable {
    public enum Failure: Error, LocalizedError, Equatable {
        case notLoggedIn
        case needsTailnet
        case needsAdmin
        case unreachable(String)
        case server(Int)

        public var errorDescription: String? {
            switch self {
            case .notLoggedIn: "Nicht angemeldet."
            case .needsTailnet: "Nur über Tailscale erreichbar. Tailscale auf dem iPhone verbinden."
            case .needsAdmin: "Der Server Monitor ist nur für Administratoren."
            case .unreachable(let reason): "Server Monitor nicht erreichbar (\(reason)). Ist Tailscale verbunden?"
            case .server(let code): "Server Monitor antwortet mit HTTP \(code)."
            }
        }
    }

    let base: URL
    let hub: URL
    let session: URLSession

    public init(toolURL: URL, hub: URL) {
        self.base = MonitorAPI.base(from: toolURL)
        self.hub = hub
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 10
        self.session = URLSession(configuration: configuration)
    }

    /// Sitzungs-ID aus dem geteilten Cookie-Speicher (vom Hub-Login gesetzt).
    func sessionID() -> String? {
        HTTPCookieStorage.shared.cookies(for: hub)?.first { $0.name == "ytdl_session" }?.value
    }

    func get<T: Decodable>(_ path: String, as type: T.Type) async throws -> T {
        let data = try await raw(path)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: data)
    }

    func raw(_ path: String) async throws -> Data {
        guard let id = sessionID() else { throw Failure.notLoggedIn }
        var request = URLRequest(url: MonitorAPI.url(base: base, path: path))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(MonitorAPI.cookieHeader(sessionID: id), forHTTPHeaderField: "Cookie")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw Failure.unreachable(error.localizedDescription)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200..<300: return data
        case 401: throw Failure.notLoggedIn
        case 403:
            let detail = String(decoding: data, as: UTF8.self)
            throw detail.contains("Tailscale") ? Failure.needsTailnet : Failure.needsAdmin
        default: throw Failure.server(status)
        }
    }

    public func summary() async throws -> MonitorAPI.Summary { try await get("summary", as: MonitorAPI.Summary.self) }
    public func processes(sort: String) async throws -> [MonitorAPI.Process] {
        try await get("processes?limit=40&sort=\(sort)", as: MonitorAPI.ProcessesResponse.self).processes
    }
    public func services() async throws -> [MonitorAPI.Service] { try await get("services", as: MonitorAPI.ServicesResponse.self).services }
    public func interfaces() async throws -> [MonitorAPI.Interface] { try await get("interfaces", as: MonitorAPI.InterfacesResponse.self).interfaces }
    /// Verlauf eines Kontexts (Netdata oder Live-Puffer des Dienstes); nil, wenn die Antwort leer ist.
    public func history(_ context: MonitorHistory.Context, range: MonitorHistory.Range) async throws -> MonitorHistory.Table? {
        MonitorHistory.parse(try await raw(MonitorHistory.path(context, range: range)))
    }
    public func containers() async throws -> [MonitorAPI.Container] { try await get("containers", as: MonitorAPI.ContainersResponse.self).containers }
}
