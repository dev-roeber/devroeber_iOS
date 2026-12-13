import SwiftUI
import Core
import ToolKit
import DesignSystem
import ToolChrome
import ToolYtdl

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
    /// Anmeldeprüfungen laut Dashboard (nil = Server liefert keine Daten).
    public private(set) var traffic: ForwardAuthTraffic?
    public var lastError: String?
    /// Von Siri/Kurzbefehlen angefordertes Tool (Katalog-ID, z. B. `ytdl`); die Tabs öffnen es.
    public var requestedToolID: String?
    /// Letzter Abruf scheiterte an der Verbindung; angezeigt wird der Offline-Stand.
    public private(set) var isOffline = false
    /// Zeitpunkt des Offline-Stands (letzte erfolgreiche Tool-Liste).
    public private(set) var cachedAt: Date?
    /// Die Sitzung lief ab und die stille Neuanmeldung war nicht möglich.
    public private(set) var sessionExpired = false
    /// Ob das iPhone das Tailnet erreicht (nil = nicht geprüft oder keine Tailnet-Tools).
    public private(set) var tailnetReachable: Bool?
    /// Zustandswechsel, die die App selbst beobachtet hat (der Server führt kein Ereignisprotokoll).
    public private(set) var events: [ToolEvent] = ToolEventLog.load()
    /// Erstes Laden nach dem Start (für Skeleton-Zustand 1.4).
    public var isInitialLoad: Bool { tools.isEmpty && isRefreshing }

    public let api: APIClient
    public let registry: ToolRegistry
    public let toolContext: ToolContext
    /// Lokal gemessener Verlauf je Tool (der Server führt keinen).
    public let telemetry: TelemetryStore
    public var tokens: DesignTokens = .schaltwerk
    @ObservationIgnored private let cache = ToolListCache()

    public init(api: APIClient, registry: ToolRegistry = ToolModules.registry) {
        self.api = api
        self.registry = registry
        self.telemetry = TelemetryStore()
        self.toolContext = ToolContext(api: api, telemetry: telemetry)
    }

    /// Eine Instanz für App und App Intents.
    public static let shared = AppModel.live()

    /// Produktivkonfiguration: devroeber.de + Schlüsselbund.
    public static func live() -> AppModel {
        SchaltwerkFonts.register()
        let environment = ServerEnvironment.production
        let api = APIClient(environment: environment,
                            credentials: KeychainCredentialStore(environment: environment,
                                                                                accessGroup: KeychainCredentialStore.sharedAccessGroup))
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
        if let cached = cache.load() {
            tools = ToolCatalog.descriptors(from: cached.tools)
            cachedAt = cached.date
        }
        guard api.hasStoredCredentials else {
            phase = .loggedOut
            return
        }
        do {
            let user = try await api.restoreSession()
            cache.saveUser(user)
            phase = .loggedIn(user)
            await refresh()
        } catch let error as APIError {
            if case .transport = error, let session = cache.lastUser() {
                // Ohne Netz: mit dem letzten Stand weiterarbeiten (Zustand 1.7 Offline).
                isOffline = true
                lastError = error.localizedDescription
                phase = .loggedIn(session)
                return
            }
            lastError = error == .notLoggedIn ? nil : error.localizedDescription
            phase = .loggedOut
        } catch {
            lastError = error.localizedDescription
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
        sessionExpired = false
        cache.saveUser(user)
        phase = .loggedIn(user)
        await refresh()
    }

    public func logout() async {
        await api.logout()
        tools = []
        healthByName = [:]
        cache.clear()
        clearEvents()
        cachedAt = nil
        sessionExpired = false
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
            cache.save(response.tools)
            cachedAt = nil
            isOffline = false
            lastError = nil
        } catch {
            handle(error)
            return
        }
        await refreshHealth()
        await probeTailnet()
    }

    /// Zustand 1.3 „Tailnet getrennt“: kurzer Abruf eines Tailnet-Tools. Jede HTTP-Antwort
    /// (auch 401/403) heißt erreichbar; nur ein Verbindungsfehler heißt getrennt.
    public func probeTailnet() async {
        guard let url = tools.first(where: { $0.scope == .tailnet })?.url else {
            tailnetReachable = nil
            return
        }
        var request = URLRequest(url: url, timeoutInterval: 4)
        request.httpMethod = "HEAD"
        do {
            _ = try await URLSession.shared.data(for: request)
            tailnetReachable = true
        } catch {
            tailnetReachable = false
        }
    }

    public func refreshHealth() async {
        do {
            let response = try await api.send(HubAPI.toolHealth)
            let previous = healthByName
            healthByName = Dictionary(response.tools.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
            recordChanges(from: previous)
            telemetry.record(response.tools)
            traffic = response.traffic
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

    /// Startet einen ytdl-Auftrag (für Kurzbefehle/Teilen-Menü). Gibt einen Klartext zurück.
    public func startYtdl(url: URL, audioOnly: Bool) async -> String {
        if user == nil { await bootstrap() }
        guard user != nil else { return "Nicht angemeldet. Bitte die App öffnen und anmelden." }
        do {
            _ = try await api.send(YtdlAPI.startJob(url: url.absoluteString, mode: audioOnly ? .mp3 : .video,
                                                    quality: nil, playlist: false))
            return audioOnly ? "ytdl lädt die Audiospur." : "ytdl lädt das Video."
        } catch {
            return "ytdl-Auftrag fehlgeschlagen: \(error.localizedDescription)"
        }
    }

    /// Laufende Aufträge (ytdl, Diktat, Upscaler) als Klartext für Siri.
    public func jobsSentence() async -> String {
        if user == nil { await bootstrap() }
        guard user != nil else { return "Nicht angemeldet. Bitte die App öffnen und anmelden." }
        return await JobsSummary.load(api: api).sentence
    }

    /// Kurzer Klartext-Status für Siri: lädt Tools und Status frisch.
    public func statusSentence() async -> String {
        if user == nil { await bootstrap() }
        guard user != nil else { return "Nicht angemeldet. Bitte die App öffnen und anmelden." }
        await refresh()
        if isOffline { return "Keine Verbindung zu \(environment.host)." }
        guard !healthByName.isEmpty else { return "Für den Status liegen keine Daten vor." }
        let broken = tools.filter { statusLevel(for: $0) == .offline }.map(\.title)
        let waiting = tools.filter { statusLevel(for: $0) == .degraded }.map(\.title)
        var sentence = "\(count(.online)) von \(tools.count) Diensten laufen."
        if !broken.isEmpty { sentence += " Gestört: " + broken.joined(separator: ", ") + "." }
        if !waiting.isEmpty { sentence += " Wartet: " + waiting.joined(separator: ", ") + "." }
        return sentence
    }

    private func recordChanges(from previous: [String: ToolHealth]) {
        guard !previous.isEmpty else { return }
        let now = Date()
        var new: [ToolEvent] = []
        for tool in tools {
            guard let after = healthByName[tool.healthName] else { continue }
            let before = previous[tool.healthName].map { StatusLevel($0.level) } ?? .unknown
            let level = StatusLevel(after.level)
            if before != level {
                new.append(ToolEvent(date: now, toolID: tool.id, toolTitle: tool.title, part: tool.part,
                                     from: before.label, to: level.label, httpStatus: after.httpStatus))
            }
        }
        guard !new.isEmpty else { return }
        events = Array((new + events).prefix(ToolEventLog.limit))
        ToolEventLog.save(events)
    }

    public func clearEvents() {
        events = []
        ToolEventLog.save([])
    }

    /// Zählt Tools je Zustand (für „11/13 aktiv“).
    public func count(_ level: StatusLevel) -> Int {
        tools.filter { statusLevel(for: $0) == level }.count
    }

    private func handle(_ error: Error) {
        if (error as? APIError) == .notLoggedIn {
            healthByName = [:]
            sessionExpired = true
            phase = .loggedOut
            lastError = nil
        } else if case .transport? = error as? APIError {
            isOffline = true
            if cachedAt == nil, !tools.isEmpty { cachedAt = cache.load()?.date }
            lastError = error.localizedDescription
        } else {
            lastError = error.localizedDescription
        }
    }
}

/// Letzte Tool-Liste und Nutzer für den Offline-Zustand (UserDefaults, kein Passwort, keine Cookies).
struct ToolListCache {
    struct Snapshot: Codable {
        var date: Date
        var tools: [RemoteTool]
    }

    private let defaults = UserDefaults.standard
    private let toolsKey = "schaltwerk.cache.tools"
    private let userKey = "schaltwerk.cache.user"

    func load() -> Snapshot? {
        guard let data = defaults.data(forKey: toolsKey) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    func save(_ tools: [RemoteTool]) {
        if let data = try? JSONEncoder().encode(Snapshot(date: Date(), tools: tools)) {
            defaults.set(data, forKey: toolsKey)
        }
    }

    func lastUser() -> UserSession? {
        guard let data = defaults.data(forKey: userKey) else { return nil }
        return try? JSONDecoder().decode(UserSession.self, from: data)
    }

    func saveUser(_ user: UserSession) {
        if let data = try? JSONEncoder().encode(user) { defaults.set(data, forKey: userKey) }
    }

    func clear() {
        defaults.removeObject(forKey: toolsKey)
        defaults.removeObject(forKey: userKey)
    }
}

/// Ein von der App beobachteter Zustandswechsel eines Tools.
public struct ToolEvent: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var date: Date
    public var toolID: String
    public var toolTitle: String
    public var part: String
    public var from: String
    public var to: String
    public var httpStatus: Int?
}

enum ToolEventLog {
    static let limit = 200
    private static let key = "schaltwerk.events"

    static func load() -> [ToolEvent] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([ToolEvent].self, from: data)) ?? []
    }

    static func save(_ events: [ToolEvent]) {
        if let data = try? JSONEncoder().encode(events) { UserDefaults.standard.set(data, forKey: key) }
    }
}
