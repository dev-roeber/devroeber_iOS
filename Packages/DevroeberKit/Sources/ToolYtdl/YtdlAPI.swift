import Foundation
import Core

/// ytdl-API (`services/ytdl-webui/server.py`, hinter Caddy unter `/ytdl/`).
/// Native Requests senden keinen Origin-Header und passieren daher den Origin-Check des Dienstes.
public enum YtdlAPI {
    static let base = "/ytdl/api"

    public enum Mode: String, Sendable, CaseIterable, Identifiable {
        case mp3, video
        public var id: String { rawValue }
        public var label: String { self == .mp3 ? "Audio (MP3)" : "Video" }
        /// Qualitätsstufen laut `QualityLiteral` im Dienst; nil = Server-Standard.
        public var qualities: [(value: String?, label: String)] {
            switch self {
            case .mp3: [(nil, "Standard"), ("320", "320 kbit/s"), ("good", "gut"), ("small", "klein")]
            case .video: [(nil, "Standard"), ("best", "beste"), ("1080", "1080p"), ("720", "720p"), ("480", "480p")]
            }
        }
    }

    struct JobBody: Encodable, Sendable {
        var mode: String
        var url: String
        var quality: String?
        var playlist: Bool
    }

    public struct JobCreated: Decodable, Sendable { public var runId: String }
    struct StopResponse: Decodable, Sendable { var status: String? }

    public static func startJob(url: String, mode: Mode, quality: String?, playlist: Bool) throws -> Endpoint<JobCreated> {
        try .json(.post, "\(base)/jobs", body: JobBody(mode: mode.rawValue, url: url, quality: quality, playlist: playlist))
    }

    static func stop(_ runID: String) -> Endpoint<StopResponse> { Endpoint(.post, "\(base)/jobs/\(runID)/stop") }

    static let runsPath = "\(base)/jobs"

    static func downloadPath(runID: String, jobID: String) -> String {
        let escaped = jobID.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&=+"))) ?? jobID
        return "\(base)/jobs/\(runID)/download?job_id=\(escaped)"
    }

    /// WebSocket für Live-Fortschritt (`/ytdl/ws`, Nachrichten `{"type":"job_update","run_id",…,"state":{…}}`).
    static func webSocketURL(_ environment: ServerEnvironment) -> URL {
        var components = URLComponents(url: environment.url(for: "/ytdl/ws"), resolvingAgainstBaseURL: false)!
        components.scheme = components.scheme == "http" ? "ws" : "wss"
        return components.url!
    }
}

/// Ein Lauf aus `state.json`. Der Dienst liefert das JSON unverändert; daher tolerant gelesen.
public struct YtdlRun: Identifiable, Sendable, Hashable {
    public struct Job: Identifiable, Sendable, Hashable {
        /// Schlüssel in `jobs` (wird für Download `job_id` gebraucht).
        public var id: String
        public var title: String?
        public var status: String
        public var percent: Double?
        public var speed: String?
        public var eta: String?
        public var error: String?

        public var isActive: Bool { YtdlRun.activeStatuses.contains(status) }
        public var isDone: Bool { status == "completed" || status == "present" }
        /// Download geht laut Dienst nur bei `completed` (nicht bei „schon vorhanden“).
        public var canDownload: Bool { status == "completed" }
        public var isFailed: Bool { status == "failed" || status == "cancelled" }
    }

    static let activeStatuses: Set<String> = ["queued", "running", "starting", "converting"]

    public var id: String
    public var url: String
    public var mode: String
    public var updated: Double
    public var finished: Bool
    public var jobs: [Job]
    /// Bei Riesen-Läufen fasst der Dienst zusammen (`jobs_summarized`), dann nur Zähler.
    public var summarizedCounts: [String: Int]?

    public var isActive: Bool { !finished && (jobs.contains(where: \.isActive) || summarizedCounts != nil) }
    public var doneCount: Int { summarizedCounts.map { ($0["completed"] ?? 0) + ($0["present"] ?? 0) } ?? jobs.filter(\.isDone).count }
    public var totalCount: Int { summarizedCounts.map { $0.values.reduce(0, +) } ?? jobs.count }

    public init?(json: [String: Any]) {
        guard let id = json["run_id"] as? String else { return nil }
        self.id = id
        url = json["url"] as? String ?? ""
        mode = json["mode"] as? String ?? ""
        updated = Self.number(json["updated"]) ?? 0
        finished = json["finished"] != nil && !(json["finished"] is NSNull)
        summarizedCounts = (json["jobs_summarized"] as? Bool == true) ? (json["job_counts"] as? [String: Int]) : nil
        let rawJobs = json["jobs"] as? [String: Any] ?? [:]
        jobs = rawJobs.compactMap { key, value in
            guard let job = value as? [String: Any] else { return nil }
            return Job(id: key,
                       title: job["title"] as? String,
                       status: job["status"] as? String ?? "unbekannt",
                       percent: Self.number(job["percent"]),
                       speed: Self.text(job["speed"]),
                       eta: Self.text(job["eta"]),
                       error: job["error"] as? String)
        }
        .sorted { ($0.title ?? $0.id) < ($1.title ?? $1.id) }
    }

    static func number(_ value: Any?) -> Double? {
        if let n = value as? NSNumber { return n.doubleValue }
        if let s = value as? String { return Double(s.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)) }
        return nil
    }

    static func text(_ value: Any?) -> String? {
        if let s = value as? String, !s.isEmpty { return s }
        if let n = value as? NSNumber { return n.stringValue }
        return nil
    }

    /// Liste aus `GET /api/jobs` (Array von Läufen).
    public static func list(from data: Data) -> [YtdlRun] {
        guard let array = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return [] }
        return array.compactMap(YtdlRun.init(json:))
    }
}
