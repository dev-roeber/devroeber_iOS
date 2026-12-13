import Foundation

/// Laufende Aufträge für das Jobs-Widget (Design 7.1 „Jobs 3 · ytdl 2 · Diktat 1“).
/// Zählt aktive Aufträge je Dienst; `nil` heißt: Dienst nicht abrufbar (z. B. keine Rechte, offline).
public struct JobsSummary: Sendable, Equatable {
    public var ytdl: Int?
    public var diktat: Int?
    public var upscaler: Int?

    public init(ytdl: Int? = nil, diktat: Int? = nil, upscaler: Int? = nil) {
        self.ytdl = ytdl
        self.diktat = diktat
        self.upscaler = upscaler
    }

    /// Summe der abrufbaren Dienste; `nil`, wenn keiner antwortete.
    public var total: Int? {
        let known = [ytdl, diktat, upscaler].compactMap { $0 }
        return known.isEmpty ? nil : known.reduce(0, +)
    }

    /// Klartext für Siri und Kurzbefehle.
    public var sentence: String {
        guard let total else { return "Für die Aufträge liegen keine Daten vor." }
        if total == 0 { return "Keine laufenden Aufträge." }
        let noun = total == 1 ? "laufender Auftrag" : "laufende Aufträge"
        return "\(total) \(noun): " + breakdown.replacingOccurrences(of: " · ", with: ", ") + "."
    }

    /// „ytdl 2 · Diktat 1“: nur Dienste mit laufenden Aufträgen.
    public var breakdown: String {
        let parts = [("ytdl", ytdl), ("Diktat", diktat), ("Upscaler", upscaler)]
            .compactMap { name, count in (count ?? 0) > 0 ? "\(name) \(count!)" : nil }
        return parts.joined(separator: " · ")
    }

    // Aktive Zustände laut den Diensten (gleich wie in den nativen Modulen).
    static let ytdlActive: Set<String> = ["queued", "running", "starting", "converting"]
    static let diktatActive: Set<String> = ["queued", "processing"]
    static let upscalerActive: Set<String> = ["queued", "waiting_for_pc", "processing"]

    /// ytdl `GET /ytdl/api/jobs`: Array von Läufen, Aufträge als Objekt `jobs` oder zusammengefasst in `job_counts`.
    public static func countYtdl(_ data: Data) -> Int? {
        guard let runs = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return nil }
        return runs.reduce(0) { sum, run in
            if let finished = run["finished"], !(finished is NSNull) { return sum }
            if run["jobs_summarized"] as? Bool == true, let counts = run["job_counts"] as? [String: Int] {
                return sum + counts.filter { ytdlActive.contains($0.key) }.values.reduce(0, +)
            }
            let jobs = run["jobs"] as? [String: Any] ?? [:]
            return sum + jobs.values.filter { job in
                ((job as? [String: Any])?["status"] as? String).map(ytdlActive.contains) ?? false
            }.count
        }
    }

    /// Diktat und Upscaler: `{"jobs": [{"status": …}]}`.
    public static func countJobs(_ data: Data, active: Set<String>) -> Int? {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let jobs = object["jobs"] as? [[String: Any]] else { return nil }
        return jobs.filter { ($0["status"] as? String).map(active.contains) ?? false }.count
    }

    /// Fragt die drei Dienste parallel ab.
    public static func load(api: APIClient) async -> JobsSummary {
        async let ytdl = fetch(api, "/ytdl/api/jobs") { countYtdl($0) }
        async let diktat = fetch(api, "/diktat/api/jobs") { countJobs($0, active: diktatActive) }
        async let upscaler = fetch(api, "/upscaler/api/jobs") { countJobs($0, active: upscalerActive) }
        return await JobsSummary(ytdl: ytdl, diktat: diktat, upscaler: upscaler)
    }

    private static func fetch(_ api: APIClient, _ path: String,
                              _ count: @Sendable (Data) -> Int?) async -> Int? {
        guard let result = try? await api.sendRaw(Endpoint<OKResponse>(.get, path)),
              (200..<300).contains(result.1.statusCode) else { return nil }
        return count(result.0)
    }
}
