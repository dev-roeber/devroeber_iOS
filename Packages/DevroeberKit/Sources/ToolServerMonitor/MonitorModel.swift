import Foundation
import Observation
import Core

/// Zustand des nativen Server Monitors. Übersicht alle 3 s, Listen beim Öffnen und alle 15 s.
@MainActor
@Observable
public final class MonitorModel {
    public enum Section: String, CaseIterable, Identifiable {
        case services = "Dienste", containers = "Container", processes = "Prozesse", network = "Netz", disks = "Speicher"
        public var id: String { rawValue }
    }

    public struct Sample: Identifiable, Hashable {
        public var time: Date
        public var cpu: Double
        public var memory: Double
        public var id: Date { time }
    }

    public private(set) var summary: MonitorAPI.Summary?
    public private(set) var history: [Sample] = []
    public private(set) var rxRate: Double?
    public private(set) var txRate: Double?
    public private(set) var services: [MonitorAPI.Service] = []
    public private(set) var containers: [MonitorAPI.Container] = []
    public private(set) var processes: [MonitorAPI.Process] = []
    public private(set) var interfaces: [MonitorAPI.Interface] = []
    public private(set) var failure: MonitorClient.Failure?
    public private(set) var otherError: String?
    public var section: Section = .services
    public var processSort = "cpu"

    let api: APIClient
    let client: MonitorClient
    @ObservationIgnored private var lastNet: (time: Date, rx: Double, tx: Double)?
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var lastListLoad = Date.distantPast

    public init(api: APIClient, toolURL: URL) {
        self.api = api
        self.client = MonitorClient(toolURL: toolURL, hub: api.environment.baseURL)
    }

    public func start() {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.refreshSummary()
                if Date.now.timeIntervalSince(self.lastListLoad) > 15 { await self.refreshSection() }
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    public func stop() {
        pollTask?.cancel()
        pollTask = nil
    }

    public func refreshAll() async {
        await refreshSummary()
        await refreshSection()
    }

    public func refreshSummary() async {
        guard let value = await load({ try await self.client.summary() }) else { return }
        summary = value
        let now = Date.now
        if let net = value.network {
            if let last = lastNet {
                let dt = now.timeIntervalSince(last.time)
                if dt > 0 {
                    rxRate = max(0, (net.rxBytes - last.rx) / dt)
                    txRate = max(0, (net.txBytes - last.tx) / dt)
                }
            }
            lastNet = (now, net.rxBytes, net.txBytes)
        }
        history.append(Sample(time: now, cpu: value.cpu.percent, memory: value.memory.percent))
        if history.count > 200 { history.removeFirst(history.count - 200) }
    }

    public func refreshSection() async {
        lastListLoad = .now
        switch section {
        case .services:
            if let list = await load({ try await self.client.services() }) {
                services = list.sorted { ($0.isFailed ? 0 : $0.isActive ? 1 : 2, $0.unit) < ($1.isFailed ? 0 : $1.isActive ? 1 : 2, $1.unit) }
            }
        case .containers:
            if let list = await load({ try await self.client.containers() }) {
                containers = list.sorted { ($0.isRunning ? 0 : 1, $0.name) < ($1.isRunning ? 0 : 1, $1.name) }
            }
        case .processes:
            if let list = await load({ try await self.client.processes(sort: self.processSort) }) { processes = list }
        case .network:
            if let list = await load({ try await self.client.interfaces() }) { interfaces = list }
        case .disks:
            break
        }
    }

    /// Bei 401 einmal die Hub-Sitzung auffrischen (stille Neuanmeldung) und erneut versuchen.
    private func load<T>(_ call: @escaping () async throws -> T) async -> T? {
        do {
            let value = try await call()
            failure = nil
            otherError = nil
            return value
        } catch MonitorClient.Failure.notLoggedIn {
            _ = try? await api.send(HubAPI.me)
            do {
                let value = try await call()
                failure = nil
                return value
            } catch let error as MonitorClient.Failure {
                failure = error
            } catch {
                otherError = error.localizedDescription
            }
        } catch let error as MonitorClient.Failure {
            failure = error
        } catch {
            otherError = "Antwort nicht lesbar: \(error.localizedDescription)"
        }
        return nil
    }
}
