import Foundation
import Observation
import Core

/// Zustand des nativen Server Monitors. Übersicht alle 3 s, Listen beim Öffnen und alle 15 s.
/// Verlauf (CPU, RAM, Netz) kommt beim Öffnen vom Server (Netdata, bis 24 h) und wird danach
/// mit den eigenen 3-s-Messungen fortgeschrieben.
@MainActor
@Observable
public final class MonitorModel {
    public enum Section: String, CaseIterable, Identifiable {
        case services = "Dienste", containers = "Container", processes = "Prozesse", network = "Netz", disks = "Speicher"
        public var id: String { rawValue }
    }

    public typealias Point = MonitorHistory.Point

    public private(set) var summary: MonitorAPI.Summary?
    public private(set) var cpuHistory: [Point] = []
    public private(set) var memoryHistory: [Point] = []
    public private(set) var rxHistory: [Point] = []
    public private(set) var txHistory: [Point] = []
    /// „netdata“, „live“ (Puffer des Dienstes seit dessen Start) oder nil (nur seit Öffnen gemessen).
    public private(set) var historySource: String?
    public private(set) var historyLoading = false
    public var historyRange: MonitorHistory.Range = .hour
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
            await self?.loadHistory()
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

    /// Holt CPU-, RAM- und Netzverlauf für `historyRange`. Fehler lassen den bisherigen Verlauf stehen.
    public func loadHistory() async {
        historyLoading = true
        defer { historyLoading = false }
        let range = historyRange
        let client = client
        async let cpu = try? client.history(.cpu, range: range)
        async let memory = try? client.history(.memory, range: range)
        async let network = try? client.history(.network, range: range)
        let (cpuTable, memoryTable, networkTable) = await (cpu, memory, network)
        guard range == historyRange else { return }
        if let table = cpuTable {
            cpuHistory = MonitorHistory.cpuPercent(table)
            historySource = table.source
        }
        if let table = memoryTable { memoryHistory = MonitorHistory.memoryPercent(table) }
        if let table = networkTable {
            let net = MonitorHistory.network(table)
            rxHistory = net.rx
            txHistory = net.tx
        }
    }

    public func refreshAll() async {
        await loadHistory()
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
                    let rx = max(0, (net.rxBytes - last.rx) / dt)
                    let tx = max(0, (net.txBytes - last.tx) / dt)
                    rxRate = rx
                    txRate = tx
                    rxHistory = Self.appending(Point(time: now, value: rx), to: rxHistory, range: historyRange)
                    txHistory = Self.appending(Point(time: now, value: tx), to: txHistory, range: historyRange)
                }
            }
            lastNet = (now, net.rxBytes, net.txBytes)
        }
        cpuHistory = Self.appending(Point(time: now, value: value.cpu.percent), to: cpuHistory, range: historyRange)
        memoryHistory = Self.appending(Point(time: now, value: value.memory.percent), to: memoryHistory, range: historyRange)
    }

    /// Hängt einen eigenen Messwert an und wirft Punkte außerhalb des Zeitraums weg.
    nonisolated static func appending(_ point: Point, to series: [Point], range: MonitorHistory.Range) -> [Point] {
        let cutoff = point.time.addingTimeInterval(-Double(range.seconds))
        var result = series.filter { $0.time >= cutoff && $0.time < point.time }
        result.append(point)
        return result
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
