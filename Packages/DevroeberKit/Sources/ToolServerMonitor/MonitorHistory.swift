import Foundation

/// Verlauf aus `GET /server/api/v1/charts/{context}?after=-N&points=P`.
///
/// Der Dienst fragt Netdata (`/api/v3/data`, `format=json2`) und reicht die Antwort als
/// `{"source":"netdata","data":{…}}` durch. Ist Netdata nicht erreichbar, liefert er seinen eigenen
/// Ringpuffer (`{"source":"live","data":[{"time","cpu","memory","load","rx","tx"}]}`, nur seit
/// Dienststart). Beide Formen werden hier in dieselbe Tabelle aus Zeit und Spaltenwerten übersetzt.
public enum MonitorHistory {
    public enum Context: String, Sendable, CaseIterable {
        case cpu, memory, network, load
    }

    /// Zeitraum der Abfrage. `points` begrenzt die Datenmenge (Server-Maximum 1000).
    public enum Range: String, Sendable, CaseIterable, Identifiable, Hashable {
        case hour = "1 h", sixHours = "6 h", day = "24 h"
        public var id: String { rawValue }
        public var seconds: Int { switch self { case .hour: 3600; case .sixHours: 21_600; case .day: 86_400 } }
        public var points: Int { switch self { case .hour: 120; case .sixHours: 180; case .day: 288 } }
    }

    public struct Point: Sendable, Hashable, Identifiable {
        public var time: Date
        public var value: Double
        public var id: Date { time }
        public init(time: Date, value: Double) { self.time = time; self.value = value }
    }

    /// Rohtabelle: Spaltennamen ohne „time“, Zeilen mit Zeit und Werten (nil = Lücke).
    public struct Table: Sendable, Equatable {
        public var source: String
        public var labels: [String]
        public var rows: [(time: Date, values: [Double?])]

        public static func == (lhs: Table, rhs: Table) -> Bool {
            lhs.source == rhs.source && lhs.labels == rhs.labels && lhs.rows.count == rhs.rows.count
                && zip(lhs.rows, rhs.rows).allSatisfy { $0.time == $1.time && $0.values == $1.values }
        }

        func column(_ name: String) -> Int? { labels.firstIndex(of: name) }
    }

    public static func path(_ context: Context, range: Range) -> String {
        "charts/\(context.rawValue)?after=-\(range.seconds)&points=\(range.points)"
    }

    /// Liest beide Antwortformen. Gibt nil zurück, wenn nichts Verwertbares darin steht.
    public static func parse(_ data: Data) -> Table? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let source = root["source"] as? String ?? "netdata"
        if let samples = root["data"] as? [[String: Any]] {
            return live(samples, source: source)
        }
        guard let wrapper = root["data"] as? [String: Any] else { return nil }
        let result = wrapper["result"] as? [String: Any] ?? wrapper
        guard let labels = result["labels"] as? [String], let rawRows = result["data"] as? [[Any]],
              labels.first == "time" else { return nil }
        var rows: [(Date, [Double?])] = []
        for raw in rawRows {
            guard let t = number(raw.first) else { continue }
            let values = raw.dropFirst().map { value(of: $0) }
            rows.append((date(t), Array(values)))
        }
        rows.sort { $0.0 < $1.0 }
        return Table(source: source, labels: Array(labels.dropFirst()), rows: rows)
    }

    private static func live(_ samples: [[String: Any]], source: String) -> Table {
        let labels = ["cpu", "memory", "load", "rx", "tx"]
        var rows: [(Date, [Double?])] = []
        for sample in samples {
            guard let t = number(sample["time"]) else { continue }
            rows.append((date(t), labels.map { number(sample[$0]) }))
        }
        rows.sort { $0.0 < $1.0 }
        return Table(source: source, labels: labels, rows: rows)
    }

    // MARK: - Kennzahlen je Kontext

    /// CPU in Prozent: Netdata `system.cpu` hat je Zustand eine Spalte (user, system, iowait …), Summe = Last.
    public static func cpuPercent(_ table: Table) -> [Point] {
        if table.source == "live" { return series(table, column: "cpu") }
        return table.rows.compactMap { row in
            let present = row.values.compactMap { $0 }
            guard !present.isEmpty else { return nil }
            return Point(time: row.time, value: min(100, max(0, present.reduce(0, +))))
        }
    }

    /// RAM in Prozent: Netdata `system.ram` (free, used, cached, buffers in MiB) → used / Summe.
    public static func memoryPercent(_ table: Table) -> [Point] {
        if table.source == "live" { return series(table, column: "memory") }
        guard let used = table.column("used") else { return [] }
        return table.rows.compactMap { row in
            guard let value = row.values[safe: used] ?? nil else { return nil }
            let total = row.values.compactMap { $0 }.map(abs).reduce(0, +)
            guard total > 0 else { return nil }
            return Point(time: row.time, value: abs(value) / total * 100)
        }
    }

    /// Netz in Byte/s, getrennt nach empfangen und gesendet.
    /// Netdata `system.net`: Kilobit/s, „sent“ negativ. Live-Puffer: Zählerstände in Byte → Differenzen.
    public static func network(_ table: Table) -> (rx: [Point], tx: [Point]) {
        if table.source == "live" {
            return (rates(series(table, column: "rx")), rates(series(table, column: "tx")))
        }
        func bytes(_ name: String) -> [Point] {
            series(table, column: name).map { Point(time: $0.time, value: abs($0.value) * 1000 / 8) }
        }
        return (bytes("received"), bytes("sent"))
    }

    /// Load-Mittel über 1 Minute (Netdata `system.load` Spalte „load1“).
    public static func load(_ table: Table) -> [Point] {
        series(table, column: table.source == "live" ? "load" : "load1")
    }

    static func series(_ table: Table, column name: String) -> [Point] {
        guard let index = table.column(name) else { return [] }
        return table.rows.compactMap { row in
            guard let value = row.values[safe: index] ?? nil else { return nil }
            return Point(time: row.time, value: value)
        }
    }

    /// Aus Zählerständen Raten pro Sekunde; Zählersprünge nach unten (Neustart) werden verworfen.
    static func rates(_ counters: [Point]) -> [Point] {
        zip(counters, counters.dropFirst()).compactMap { previous, next in
            let dt = next.time.timeIntervalSince(previous.time)
            let delta = next.value - previous.value
            guard dt > 0, delta >= 0 else { return nil }
            return Point(time: next.time, value: delta / dt)
        }
    }

    // MARK: - Hilfen

    private static func number(_ any: Any?) -> Double? {
        switch any {
        case let value as NSNumber: value.doubleValue
        case let value as String: Double(value)
        default: nil
        }
    }

    /// json2 liefert je Punkt `[Wert, Anomalierate, Annotation]`, andere Formate nur den Wert.
    private static func value(of any: Any) -> Double? {
        if let array = any as? [Any] { return number(array.first) }
        return number(any)
    }

    /// Netdata-json2-Zeitstempel sind Millisekunden, der Live-Puffer liefert Sekunden.
    private static func date(_ t: Double) -> Date {
        Date(timeIntervalSince1970: t > 100_000_000_000 ? t / 1000 : t)
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
