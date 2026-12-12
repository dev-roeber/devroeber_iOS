import SwiftUI
import Core
import ToolKit
import DesignSystem

/// App-weiter Zustand: Anmeldung, Tool-Liste, Live-Status.
@MainActor
@Observable
public final class AppModel {
    public enum Phase: Equatable {
        case launching
        case loggedOut
        case loggedIn(UserSession)
    }

    public private(set) var phase: Phase = .launching
    public private(set) var tools: [ToolDescriptor] = []
    public private(set) var healthByName: [String: ToolHealth] = [:]
    public private(set) var isRefreshing = false
    public private(set) var lastHealthUpdate: Date?
    public var lastError: String?

    public let api: APIClient
    public let registry: ToolRegistry
    public let toolContext: ToolContext
    public var tokens: DesignTokens = .neutral

    public init(api: APIClient, registry: ToolRegistry = ToolModules.registry) {
        self.api = api
        self.registry = registry
        self.toolContext = ToolContext(api: api)
    }

    /// Produktivkonfiguration: devroeber.de + Schlüsselbund.
    public static func live() -> AppModel {
        let environment = ServerEnvironment.production
        let api = APIClient(environment: environment,
                            credentials: KeychainCredentialStore(environment: environment))
        return AppModel(api: api)
    }

    public var environment: ServerEnvironment { api.environment }

    public var user: UserSession? {
        if case .loggedIn(let user) = phase { return user }
        return nil
    }

    // MARK: Lebenszyklus

    public func bootstrap() async {
        guard phase == .launching else { return }
        guard api.hasStoredCredentials else {
            phase = .loggedOut
            return
        }
        do {
            let user = try await api.restoreSession()
            phase = .loggedIn(user)
            await refresh()
        } catch {
            lastError = (error as? APIError) == .notLoggedIn ? nil : error.localizedDescription
            phase = .loggedOut
        }
    }

    public func didBecomeActive() async {
        guard user != nil else { return }
        await refresh()
    }

    public func login(username: String, password: String) async throws {
        let user = try await api.login(username: username, password: password)
        lastError = nil
        phase = .loggedIn(user)
        await refresh()
    }

    public func logout() async {
        await api.logout()
        tools = []
        healthByName = [:]
        phase = .loggedOut
    }

    // MARK: Daten

    public func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let response = try await api.send(HubAPI.tools)
            tools = ToolCatalog.descriptors(from: response.tools)
            lastError = nil
        } catch {
            handle(error)
            return
        }
        await refreshHealth()
    }

    public func refreshHealth() async {
        do {
            let response = try await api.send(HubAPI.toolHealth)
            healthByName = Dictionary(response.tools.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
            lastHealthUpdate = Date()
        } catch {
            handle(error)
        }
    }

    public func module(for tool: ToolDescriptor) -> any ToolModule {
        registry.module(for: tool)
    }

    public func health(for tool: ToolDescriptor) -> ToolHealth? {
        healthByName[tool.healthName]
    }

    public func statusLevel(for tool: ToolDescriptor) -> StatusLevel {
        guard let health = health(for: tool) else { return .unknown }
        return StatusLevel(health.level)
    }

    private func handle(_ error: Error) {
        if (error as? APIError) == .notLoggedIn {
            tools = []
            healthByName = [:]
            phase = .loggedOut
            lastError = "Sitzung abgelaufen. Bitte neu anmelden."
        } else {
            lastError = error.localizedDescription
        }
    }
}

extension StatusLevel {
    init(_ level: ToolHealth.Level) {
        switch level {
        case .online: self = .online
        case .degraded: self = .degraded
        case .offline: self = .offline
        case .unknown: self = .unknown
        }
    }
}
