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
        public var samples: Int = 0
        public var failures: Int = 0
        public var latencies: [Double] = []
    }

    /// Schlüssel = Feldnummer seit 1970 (`Int(zeit / 1800)`).
    public private(set) var slots: [Int: Slot] = [:]

    public init() {}

    static func slotIndex(_ date: Date) -> Int { Int((date.timeIntervalSince1970 / slotSeconds).rounded(.down)) }

    /// Nimmt einen Messpunkt auf und wirft Felder älter als 24 h weg.
    public mutating func record(latencyMs: Double?, ok: Bool, at date: Date) {
        let index = Self.slotIndex(date)
        var slot = slots[index] ?? Slot()
        slot.samples += 1
        if !ok { slot.failures += 1 }
        if let latencyMs, latencyMs >= 0 {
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
            entry.record(latencyMs: tool.latencyMs, ok: tool.level != .offline, at: date)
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
