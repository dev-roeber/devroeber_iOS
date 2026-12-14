import Foundation
import Core

/// Diktat-API (Dienst `services/diktat/server.py`, hinter Caddy unter `/diktat/`).
/// Zugriff mit der Dashboard-Session (`require_login`), kein Origin-Check im Dienst.
public enum DiktatAPI {
    static let base = "/diktat/api"

    public struct Status: Decodable, Sendable, Hashable {
        public var backend: String?
        public var reason: String?
        public var user: String?
        public var isAdmin: Bool?
    }

    /// Auftrag aus `GET /api/jobs` (Upload-Transkription).
    public struct Job: Decodable, Sendable, Identifiable, Hashable {
        public var id: String
        public var filename: String?
        public var status: String
        public var phase: String?
        public var progress: Double?
        public var chunksDone: Int?
        public var chunksTotal: Int?
        public var backend: String?
        public var error: String?
        public var dictationId: String?
        public var created: Double
        public var speakers: Int?
        public var live: Bool?
        public var resumable: Bool?

        public var isActive: Bool { status == "queued" || status == "processing" }
        public var isPaused: Bool { status == "paused" }
        public var isDone: Bool { status == "done" }
        public var isFailed: Bool { status == "error" }

        public var statusLabel: String {
            switch status {
            case "queued": return "wartet"
            case "processing": return phase ?? "transkribiert"
            case "paused": return "pausiert"
            case "done": return "fertig"
            case "error": return "Fehler"
            case "cancelled": return "abgebrochen"
            default: return phase ?? status
            }
        }
    }

    /// Eintrag aus `GET /api/dictations` (Verlauf, Vorschau 240 Zeichen).
    public struct DictationSummary: Decodable, Sendable, Identifiable, Hashable {
        public var id: String
        public var title: String?
        public var created: Double
        public var updated: Double?
        public var source: String?
        public var durationS: Double?
        public var backend: String?
        public var vaultPath: String?
        public var cleanStyle: String?
        public var preview: String?
    }

    /// Vollständiges Diktat (`GET /api/dictations/{id}`, Zeile der Tabelle `dictations`).
    public struct Dictation: Decodable, Sendable, Identifiable, Hashable {
        public var id: String
        public var title: String?
        public var created: Double
        public var updated: Double?
        public var source: String?
        public var durationS: Double?
        public var backend: String?
        public var textRaw: String?
        public var textClean: String?
        public var cleanStyle: String?
        public var vaultPath: String?
        public var speakersJson: String?

        /// Sprecher-Kennungen, z. B. ["0": "Sprecher 1"].
        public var speakers: [String: String] {
            guard let speakersJson, let data = speakersJson.data(using: .utf8),
                  let dict = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
            return dict
        }
    }

    /// KI-Aufräumen im Dienst (Server-LLM über den Router).
    public enum CleanStyle: String, CaseIterable, Identifiable, Sendable {
        case aufraeumen, email, stichpunkte
        public var id: String { rawValue }
        public var label: String {
            switch self {
            case .aufraeumen: "Aufräumen"
            case .email: "E-Mail"
            case .stichpunkte: "Stichpunkte"
            }
        }
    }

    struct JobsResponse: Decodable, Sendable { var jobs: [Job] }
    struct DictationsResponse: Decodable, Sendable { var dictations: [DictationSummary] }
    struct UploadResponse: Decodable, Sendable { var jobId: String }
    struct OK: Decodable, Sendable { var ok: Bool? }
    struct PatchBody: Encodable, Sendable { var title: String?; var text_raw: String?; var text_clean: String? }
    struct StyleBody: Encodable, Sendable { var style: String }
    struct VersionBody: Encodable, Sendable { var version: String }

    static let status = Endpoint<Status>(.get, "\(base)/status")
    static let jobs = Endpoint<JobsResponse>(.get, "\(base)/jobs")
    static let prepareLive = Endpoint<OK>(.post, "\(base)/live/prepare")

    static func dictations(query: String) -> Endpoint<DictationsResponse> {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty, let encoded = q.addingPercentEncoding(withAllowedCharacters: .urlQueryValueAllowed) else {
            return Endpoint(.get, "\(base)/dictations")
        }
        return Endpoint(.get, "\(base)/dictations?q=\(encoded)")
    }

    static func dictation(_ id: String) -> Endpoint<Dictation> { Endpoint(.get, "\(base)/dictations/\(id)") }
    static func deleteDictation(_ id: String) -> Endpoint<OK> { Endpoint(.delete, "\(base)/dictations/\(id)") }
    static func patch(_ id: String, title: String? = nil, raw: String? = nil, clean: String? = nil) throws -> Endpoint<Dictation> {
        try .json(.patch, "\(base)/dictations/\(id)", body: PatchBody(title: title, text_raw: raw, text_clean: clean))
    }
    static func clean(_ id: String, style: CleanStyle) throws -> Endpoint<Dictation> {
        try .json(.post, "\(base)/dictations/\(id)/clean", body: StyleBody(style: style.rawValue))
    }
    static func vault(_ id: String, clean: Bool) throws -> Endpoint<Dictation> {
        try .json(.post, "\(base)/dictations/\(id)/vault", body: VersionBody(version: clean ? "clean" : "raw"))
    }
    static func renameSpeakers(_ id: String, names: [String: String]) throws -> Endpoint<Dictation> {
        try .json(.post, "\(base)/dictations/\(id)/speakers", body: ["names": names])
    }

    static func pause(_ id: String) -> Endpoint<Job> { Endpoint(.post, "\(base)/jobs/\(id)/pause") }
    static func resume(_ id: String) -> Endpoint<Job> { Endpoint(.post, "\(base)/jobs/\(id)/resume") }
    static func cancel(_ id: String) -> Endpoint<Job> { Endpoint(.post, "\(base)/jobs/\(id)/cancel") }
    static func deleteJob(_ id: String) -> Endpoint<OK> { Endpoint(.delete, "\(base)/jobs/\(id)") }

    /// `POST /api/upload` als multipart/form-data (Felder file, speakers, live, language).
    static func upload(filename: String, data: Data, speakers: String, language: String,
                       boundary: String = "devroeber-\(UUID().uuidString)") -> Endpoint<UploadResponse> {
        let body = multipart(boundary: boundary, fields: ["speakers": speakers, "live": "0", "language": language],
                             file: (field: "file", filename: filename, data: data))
        return Endpoint(.post, "\(base)/upload", body: body, contentType: "multipart/form-data; boundary=\(boundary)")
    }

    public static func multipart(boundary: String, fields: [String: String],
                                 file: (field: String, filename: String, data: Data)) -> Data {
        var body = Data()
        func line(_ text: String) { body.append(Data((text + "\r\n").utf8)) }
        for (name, value) in fields.sorted(by: { $0.key < $1.key }) {
            line("--\(boundary)")
            line("Content-Disposition: form-data; name=\"\(name)\"")
            line("")
            line(value)
        }
        let safeName = file.filename.replacingOccurrences(of: "\"", with: "'")
        line("--\(boundary)")
        line("Content-Disposition: form-data; name=\"\(file.field)\"; filename=\"\(safeName)\"")
        line("Content-Type: application/octet-stream")
        line("")
        body.append(file.data)
        line("")
        line("--\(boundary)--")
        return body
    }

    static func exportPath(_ id: String, markdown: Bool, clean: Bool) -> String {
        "\(base)/dictations/\(id)/export?fmt=\(markdown ? "md" : "txt")&version=\(clean ? "clean" : "raw")"
    }

    /// WebSocket fürs Live-Diktat: PCM16 mono 16 kHz als Binärpakete, Ende mit {"type":"stop"}.
    public static func liveURL(_ environment: ServerEnvironment, language: String, speakers: Bool) -> URL {
        var components = URLComponents(url: environment.url(for: "/diktat/ws/live"), resolvingAgainstBaseURL: false)!
        components.scheme = components.scheme == "http" ? "ws" : "wss"
        components.queryItems = [URLQueryItem(name: "lang", value: language)]
            + (speakers ? [URLQueryItem(name: "speakers", value: "2")] : [])
        return components.url!
    }
}

extension CharacterSet {
    static let urlQueryValueAllowed: CharacterSet = {
        var set = CharacterSet.urlQueryAllowed
        set.remove(charactersIn: "&=+?#")
        return set
    }()
}

extension DiktatAPI {
    /// Lädt eine Audiodatei zum Transkribieren hoch (multipart, im Speicher gemappt).
    /// Genutzt von der Diktat-Seite und der Teilen-Erweiterung.
    /// - Parameters: speakers „auto“ (Sprecher erkennen) oder „off“; language „de“ oder „en“.
    public static func uploadFile(api: APIClient, fileAt url: URL, speakers: String, language: String) async throws {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        _ = try await api.send(upload(filename: url.lastPathComponent, data: data, speakers: speakers, language: language))
    }
}
