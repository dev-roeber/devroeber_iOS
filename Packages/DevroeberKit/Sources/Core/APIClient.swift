import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Zentraler Zugang zum Hub.
///
/// - Login per `POST /api/auth/login`, Sitzung als Cookie im geteilten Cookie-Speicher.
/// - Bei 401 auf einem geschützten Endpunkt: genau eine stille Neuanmeldung mit den
///   Zugangsdaten aus dem Schlüsselbund, danach ein Wiederholungsversuch.
///   Parallele 401er teilen sich dieselbe Neuanmeldung.
/// - Alle Login-Versuche laufen durch `LoginThrottle` (Server-Limit 5/min).
public actor APIClient {
    public nonisolated let environment: ServerEnvironment
    private let transport: any HTTPTransport
    private let credentials: any CredentialStore
    private let throttle: LoginThrottle
    private var reloginTask: Task<UserSession, Error>?
    public private(set) var currentUser: UserSession?

    public init(environment: ServerEnvironment = .production,
                transport: any HTTPTransport = URLSessionTransport(),
                credentials: any CredentialStore,
                throttle: LoginThrottle = LoginThrottle()) {
        self.environment = environment
        self.transport = transport
        self.credentials = credentials
        self.throttle = throttle
    }

    public nonisolated var hasStoredCredentials: Bool {
        ((try? credentials.load()) ?? nil) != nil
    }

    // MARK: Anmeldung

    /// Interaktive Anmeldung aus dem Login-Formular.
    @discardableResult
    public func login(username: String, password: String, remember: Bool = true) async throws -> UserSession {
        let creds = Credentials(username: username, password: password)
        let session = try await performLogin(creds)
        if remember {
            try credentials.save(creds)
        }
        currentUser = session
        return session
    }

    /// Beim App-Start: vorhandene Sitzung prüfen, sonst still neu anmelden.
    @discardableResult
    public func restoreSession() async throws -> UserSession {
        let user = try await send(HubAPI.me)
        currentUser = user
        return user
    }

    /// Stille Neuanmeldung (z. B. nach dem 30-Minuten-Idle-Timeout). Parallele Aufrufe werden zusammengefasst.
    @discardableResult
    public func reauthenticate() async throws -> UserSession {
        if let reloginTask {
            return try await reloginTask.value
        }
        guard let stored = try credentials.load() else {
            currentUser = nil
            throw APIError.notLoggedIn
        }
        let task = Task { try await self.performLogin(stored) }
        reloginTask = task
        defer { reloginTask = nil }
        do {
            let session = try await task.value
            currentUser = session
            return session
        } catch APIError.invalidCredentials {
            // Passwort wurde serverseitig geändert: gespeicherte Daten verwerfen, nicht weiter probieren.
            try? credentials.delete()
            currentUser = nil
            throw APIError.notLoggedIn
        }
    }

    public func logout() async {
        _ = try? await send(HubAPI.logout)
        try? credentials.delete()
        currentUser = nil
        Self.clearCookies(for: environment)
    }

    // MARK: Requests

    public func send<Response>(_ endpoint: Endpoint<Response>) async throws -> Response {
        let (data, response) = try await perform(endpoint)
        if response.statusCode == 401, endpoint.requiresAuth {
            try await reauthenticate()
            let (retryData, retryResponse) = try await perform(endpoint)
            return try decode(Response.self, data: retryData, response: retryResponse)
        }
        return try decode(Response.self, data: data, response: response)
    }

    /// Rohzugriff für Module, die Binärdaten o. Ä. brauchen (mit derselben 401-Behandlung).
    public func sendRaw<Response>(_ endpoint: Endpoint<Response>) async throws -> (Data, HTTPURLResponse) {
        let first = try await perform(endpoint)
        if first.1.statusCode == 401, endpoint.requiresAuth {
            try await reauthenticate()
            return try await perform(endpoint)
        }
        return first
    }

    // MARK: Intern

    private func performLogin(_ creds: Credentials) async throws -> UserSession {
        try await throttle.acquire()
        let body = try JSONEncoder().encode(LoginRequestBody(username: creds.username, password: creds.password))
        let request = makeRequest(method: .post, path: "/api/auth/login", body: body)
        let (data, response) = try await transmit(request)
        switch response.statusCode {
        case 200..<300:
            return try decodeBody(UserSession.self, from: data)
        case 401:
            throw APIError.invalidCredentials
        case 429:
            await throttle.registerServerLockout()
            throw APIError.rateLimited(Self.detail(from: data))
        default:
            throw APIError.server(status: response.statusCode, message: Self.detail(from: data))
        }
    }

    private func perform<Response>(_ endpoint: Endpoint<Response>) async throws -> (Data, HTTPURLResponse) {
        var request = makeRequest(method: endpoint.method, path: endpoint.path, body: endpoint.body,
                                  contentType: endpoint.contentType)
        for (name, value) in endpoint.headers { request.setValue(value, forHTTPHeaderField: name) }
        return try await transmit(request)
    }

    private func transmit(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            return try await transport.send(request)
        } catch let error as APIError {
            throw error
        } catch {
            throw APIError.transport(error.localizedDescription)
        }
    }

    private func makeRequest(method: HTTPMethod, path: String, body: Data?,
                             contentType: String = "application/json") -> URLRequest {
        var request = URLRequest(url: environment.url(for: path))
        request.httpMethod = method.rawValue
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if method != .get {
            // Die Same-Origin-Prüfung des Hubs verlangt JSON als Content-Type (außer bei Binär-Uploads).
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")
            request.httpBody = body ?? Data("{}".utf8)
        }
        return request
    }

    private func decode<T: Decodable>(_ type: T.Type, data: Data, response: HTTPURLResponse) throws -> T {
        switch response.statusCode {
        case 200..<300:
            return try decodeBody(type, from: data)
        case 401:
            currentUser = nil
            throw APIError.notLoggedIn
        case 403:
            throw APIError.forbidden(Self.detail(from: data))
        case 429:
            throw APIError.rateLimited(Self.detail(from: data))
        default:
            throw APIError.server(status: response.statusCode, message: Self.detail(from: data))
        }
    }

    private func decodeBody<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw APIError.decoding(String(describing: error).prefix(200).description)
        }
    }

    private static func detail(from data: Data) -> String? {
        (try? JSONDecoder().decode(ErrorBody.self, from: data))?.detail
    }

    private static func clearCookies(for environment: ServerEnvironment) {
        let storage = HTTPCookieStorage.shared
        for cookie in storage.cookies(for: environment.baseURL) ?? [] {
            storage.deleteCookie(cookie)
        }
    }
}
