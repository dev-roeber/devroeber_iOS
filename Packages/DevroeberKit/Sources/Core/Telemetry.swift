import Foundation

/// Verlauf eines Tools über 24 h in 48 Feldern zu je 30 min (Design „Heatmap-Streifen“).
///
/// Der Server führt keinen Verlauf je Tool. Die App misst deshalb selbst: Jede Abfrage von
/// `/api/tools/health` legt Antwortzeit und Zustand in das passende 30-min-Feld. Felder ohne
/// Messung bleiben leer und werden als „keine Daten“ gezeigt.
public struct TelemetrySeries: Codable, Sendable, Hashable {
    public static let slotSeconds: TimeInterval = 1800
    public static let slotCount = 48

    public struct Slot: Codable, Sendable, Hashable {
        // Optional for windows saved before the status breakdown was introduced.
        var online: Int?
        var degraded: Int?
        var unknown: Int?
        var stopped: Int?
        var lastStatus: Int?
        var lastDate: Date?
        var lastLatency: Double?
        public var samples: Int = 0
        public var failures: Int = 0
        public var latencies: [Double] = []
    }

    /// Schlüssel = Feldnummer seit 1970 (`Int(zeit / 1800)`).
    public private(set) var slots: [Int: Slot] = [:]

    public init() {}

    static func slotIndex(_ date: Date) -> Int { Int((date.timeIntervalSince1970 / slotSeconds).rounded(.down)) }

    /// Nimmt einen Messpunkt auf und wirft Felder älter als 24 h weg.
    public mutating func record(latencyMs: Double?, ok: Bool, at date: Date, tool: ToolHealth? = nil) {
        let index = Self.slotIndex(date)
        var slot = slots[index] ?? Slot()
        slot.samples += 1
        if !ok { slot.failures += 1 }
        if let tool {
            if tool.isStopped { slot.stopped = (slot.stopped ?? 0) + 1 }
            else {
                switch tool.level {
                case .online: slot.online = (slot.online ?? 0) + 1
                case .degraded: slot.degraded = (slot.degraded ?? 0) + 1
                case .unknown: slot.unknown = (slot.unknown ?? 0) + 1
                case .offline: break
                }
            }
        }
        let latencyMs = latencyMs.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        if date >= (slot.lastDate ?? .distantPast) {
            slot.lastDate = date
            slot.lastStatus = tool?.httpStatus
            slot.lastLatency = latencyMs
        }
        if let latencyMs {
            slot.latencies.append(latencyMs)
            // Pro Feld höchstens 60 Werte behalten (Abfrage etwa alle 30 s).
            if slot.latencies.count > 60 { slot.latencies.removeFirst(slot.latencies.count - 60) }
        }
        slots[index] = slot
        let oldest = index - Self.slotCount + 1
        slots = slots.filter { $0.key >= oldest }
    }

    /// Die 48 Felder bis `now`, ältestes zuerst. `nil` = keine Messung in diesem Feld.
    public func window(now: Date) -> [Slot?] {
        let last = Self.slotIndex(now)
        return (0..<Self.slotCount).map { slots[last - Self.slotCount + 1 + $0] }
    }

    /// Werte 0…1 für den Heatmap-Streifen: Antwortzeit relativ zur höchsten im Fenster,
    /// Ausfälle zählen als Spitze. `nil` = keine Messung.
    public func heat(now: Date) -> [Double?] {
        let window = window(now: now)
        let peak = window.compactMap { $0?.latencies.max() }.max() ?? 0
        return window.map { slot in
            guard let slot, slot.samples > 0 else { return nil }
            if slot.failures > 0 { return 1 }
            guard peak > 0, let worst = slot.latencies.max() else { return 0 }
            return min(1, worst / peak)
        }
    }

    /// 95. Perzentil der Antwortzeiten im Fenster, `nil` ohne Messwerte.
    public func p95(now: Date) -> Double? {
        let values = window(now: now).compactMap { $0 }.flatMap(\.latencies).sorted()
        guard !values.isEmpty else { return nil }
        let rank = Int((Double(values.count) * 0.95).rounded(.up)) - 1
        return values[min(max(rank, 0), values.count - 1)]
    }

    /// Anzahl gemessener Felder (für „x von 48 Feldern gemessen“).
    public func measuredSlots(now: Date) -> Int { window(now: now).compactMap { $0 }.count }
}

/// Lokal gemessener Verlauf aller Tools, gespeichert in den UserDefaults der App.
@MainActor
public final class TelemetryStore {
    public private(set) var series: [String: TelemetrySeries]
    private let defaults: UserDefaults
    private let key = "telemetry.v1"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: key),
           let decoded = try? JSONDecoder().decode([String: TelemetrySeries].self, from: data) {
            series = decoded
        } else {
            series = [:]
        }
    }

    /// Nimmt eine Health-Antwort auf (ein Messpunkt je Tool).
    public func record(_ tools: [ToolHealth], at date: Date = Date()) {
        for tool in tools {
            var entry = series[tool.name] ?? TelemetrySeries()
            entry.record(latencyMs: tool.latencyMs, ok: tool.level != .offline, at: date, tool: tool)
            series[tool.name] = entry
        }
        if let data = try? JSONEncoder().encode(series) {
            defaults.set(data, forKey: key)
        }
    }

    public func series(for healthName: String) -> TelemetrySeries {
        series[healthName] ?? TelemetrySeries()
    }

    public func clear() {
        series = [:]
        defaults.removeObject(forKey: key)
    }
}

extension TelemetrySeries {
    public struct Summary: Sendable {
        public let samples: Int
        public let failures: Int
        public let measured: Int
        public let fields: Int
        public let latencies: Int
        public let minimum: Double?
        public let median: Double?
        public let average: Double?
        public let p95: Double?
        public let maximum: Double?
        public let lastDate: Date?
        public let lastStatus: Int?
        public let lastLatency: Double?
        public let online: Int
        public let degraded: Int
        public let unknown: Int
        public let stopped: Int
        public let historical: Int
    }

    public func summary(now: Date, hours: Int = 24) -> Summary {
        let span = window(now: now).suffix(min(24, max(1, hours)) * 2)
        let recorded = span.compactMap { $0 }
        let sorted = recorded.flatMap(\.latencies).filter(\.isFinite).sorted()
        let n = sorted.count
        let latest = recorded.last
        let samples = recorded.reduce(0) { $0 + $1.samples }
        let failures = recorded.reduce(0) { $0 + $1.failures }
        let online = recorded.reduce(0) { $0 + ($1.online ?? 0) }
        let degraded = recorded.reduce(0) { $0 + ($1.degraded ?? 0) }
        let unknown = recorded.reduce(0) { $0 + ($1.unknown ?? 0) }
        let stopped = recorded.reduce(0) { $0 + ($1.stopped ?? 0) }
        return Summary(samples: samples, failures: failures, measured: recorded.count, fields: span.count,
                       latencies: n, minimum: sorted.first,
                       median: n == 0 ? nil : (sorted[(n - 1) / 2] + sorted[n / 2]) / 2,
                       average: n == 0 ? nil : sorted.reduce(0, +) / Double(n),
                       p95: n == 0 ? nil : sorted[Int(ceil(Double(n) * 0.95)) - 1],
                       maximum: sorted.last, lastDate: latest?.lastDate, lastStatus: latest?.lastStatus,
                       lastLatency: latest?.lastLatency, online: online, degraded: degraded, unknown: unknown,
                       stopped: stopped, historical: max(0, samples - failures - online - degraded - unknown - stopped))
    }
}
