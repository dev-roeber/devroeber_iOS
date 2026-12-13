import Foundation

/// Gesamtzustand für Widgets (Design 7.1 „Schaltwerk · Alles im Fluss · 11/13“), berechnet aus `/api/tools/health`.
public struct StatusSnapshot: Sendable, Equatable {
    /// Ein Tool im Widget (Name wie in `/api/tools/health`, Anzeige-Label, Zustand).
    public struct Tool: Sendable, Equatable {
        public var name: String
        public var label: String
        public var level: ToolHealth.Level
        public var stopped: Bool

        public init(name: String, label: String, level: ToolHealth.Level, stopped: Bool = false) {
            self.name = name
            self.label = label
            self.level = level
            self.stopped = stopped
        }
    }

    public var tools: [Tool] = []
    /// Anmeldeprüfungen (forward_auth) laut Server; nil = keine Daten.
    public var traffic: ForwardAuthTraffic?
    public var online: Int
    public var total: Int
    public var problems: [String]
    public var date: Date

    public init(online: Int, total: Int, problems: [String], date: Date) {
        self.online = online
        self.total = total
        self.problems = problems
        self.date = date
    }

    /// Bewusst beendete Tools zählen nicht als Problem und nicht als aktiv.
    public init(response: ToolHealthResponse, date: Date = Date()) {
        self.init(health: response.tools, date: date)
        traffic = response.traffic
    }

    /// Kurzform für das Widget, z. B. „12,4/min“; nil = Server liefert keine Daten.
    public var trafficShort: String? {
        guard let traffic else { return nil }
        let rate = traffic.perMinute.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "de_DE")))
        return "\(rate)/min"
    }

    public init(health: [ToolHealth], date: Date = Date()) {
        let counted = health.filter { !$0.isStopped }
        online = counted.filter { $0.level == .online }.count
        total = counted.count
        problems = counted.filter { $0.level == .offline || $0.level == .degraded }.map { $0.label ?? $0.name }
        tools = health.map { Tool(name: $0.name, label: $0.label ?? $0.name, level: $0.level, stopped: $0.isStopped) }
        self.date = date
    }

    /// Kopfzeile wie im Design.
    public var headline: String {
        if total == 0 { return "keine Daten" }
        return problems.isEmpty ? "Alles im Fluss" : "\(problems.count) gestört"
    }
}

#if canImport(ActivityKit)
import ActivityKit

/// Live-Aktivität für einen laufenden ytdl-Auftrag (Design 7.2).
public struct YtdlActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var title: String
        public var percent: Double?
        public var speed: String?
        public var eta: String?
        public var finished: Bool

        public init(title: String, percent: Double?, speed: String?, eta: String?, finished: Bool) {
            self.title = title
            self.percent = percent
            self.speed = speed
            self.eta = eta
            self.finished = finished
        }
    }

    public var runID: String

    public init(runID: String) {
        self.runID = runID
    }
}
#endif
