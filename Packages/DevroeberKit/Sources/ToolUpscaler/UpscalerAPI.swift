import Foundation
import Core

/// Upscaler-API (Dienst `services/upscale/server.py`, hinter Caddy unter `/upscaler/`).
/// Zugriff mit der Dashboard-Session (`require_login`); die Origin-Prüfung greift nur, wenn ein
/// Origin-Header gesendet wird – native Requests senden keinen.
public enum UpscalerAPI {
    static let base = "/upscaler/api"
    /// Stückgröße für Uploads; der Dienst schreibt sequenziell und prüft nur den Offset.
    static let chunkSize: Int64 = 8 * 1024 * 1024

    public enum MediaType: String, Codable, Sendable, CaseIterable, Identifiable {
        case photo, video
        public var id: String { rawValue }
        public var label: String { self == .photo ? "Foto" : "Video" }
    }

    public enum QualityMode: String, Codable, Sendable, CaseIterable, Identifiable {
        case fast, quality
        public var id: String { rawValue }
        public var label: String { self == .fast ? "Schnell" : "Qualität" }
    }

    public enum Model: String, Codable, Sendable, CaseIterable, Identifiable {
        case general, anime
        public var id: String { rawValue }
        public var label: String { self == .general ? "Allgemein" : "Anime/Zeichnung" }
    }

    public enum OutputFormat: String, Codable, Sendable, CaseIterable, Identifiable {
        case png, jpg, webp
        public var id: String { rawValue }
        public var label: String { rawValue.uppercased() }
    }

    public enum Codec: String, Codable, Sendable, CaseIterable, Identifiable {
        case h264, h265
        public var id: String { rawValue }
        public var label: String { self == .h264 ? "H.264" : "H.265" }
    }

    /// Einstellungen eines neuen Auftrags (Standardwerte wie im Dienst).
    public struct Options: Sendable, Hashable {
        public var scale = 4
        public var faceRestore = false
        public var qualityMode: QualityMode = .quality
        public var model: Model = .general
        public var outputFormat: OutputFormat = .png
        public var codec: Codec = .h264
        public init() {}
    }

    public struct Telemetry: Decodable, Sendable, Hashable {
        public var phase: String?
        public var phaseProgress: Double?
        public var etaSeconds: Double?
        public var fps: Double?
        public var framesDone: Double?
        public var framesTotal: Double?
        public var sourceWidth: Double?
        public var sourceHeight: Double?
        public var outputWidth: Double?
        public var outputHeight: Double?
        public var backend: String?
        public var transferBytes: Double?
        public var transferTotal: Double?
    }

    public struct Job: Decodable, Sendable, Identifiable, Hashable {
        public var id: String
        public var filename: String
        public var mediaType: String
        public var scale: Int?
        public var faceRestore: Bool?
        public var qualityMode: String?
        public var model: String?
        public var outputFormat: String?
        public var codec: String?
        public var status: String
        public var progress: Double?
        public var error: String?
        public var pausePending: Bool?
        public var created: Double
        public var updated: Double?
        public var durationSeconds: Double?
        public var telemetry: Telemetry?
        public var resultSizeBytes: Int64?
        public var downloadable: Bool?
        public var resultExpired: Bool?
        public var previewBefore: Bool?
        public var previewAfter: Bool?

        /// Wartend, wartet auf GPU-PC oder läuft (`ACTIVE_STATUSES` im Dienst).
        public var isActive: Bool { ["queued", "waiting_for_pc", "processing"].contains(status) }
        public var isPaused: Bool { status == "paused" }
        public var isDone: Bool { status == "done" }
        public var isFailed: Bool { status == "failed" }
        public var canDownload: Bool { isDone && downloadable == true }
        public var isVideo: Bool { mediaType == "video" }

        public var statusLabel: String {
            switch status {
            case "queued": return "wartet"
            case "waiting_for_pc": return "wartet auf GPU-PC"
            case "processing": return telemetry?.phase == "transferring" ? "überträgt Ergebnis" : "rechnet"
            case "paused": return pausePending == true ? "pausiert (PC bestätigt noch)" : "pausiert"
            case "done": return resultExpired == true ? "fertig · Ergebnis gelöscht" : "fertig"
            case "failed": return "Fehler"
            default: return status
            }
        }
    }

    public struct GPUMetrics: Decodable, Sendable, Hashable {
        public var utilizationPercent: Double?
        public var memoryUsedMib: Double?
        public var memoryTotalMib: Double?
        public var temperatureC: Double?
        public var powerW: Double?
    }

    public struct GPUStatus: Decodable, Sendable, Hashable {
        public var pcOnline: Bool
        public var gpu: String?
        public var gpuMetrics: GPUMetrics?
        public var ageSeconds: Double?
        public var stale: Bool?
        public var available: Bool?

        enum CodingKeys: String, CodingKey { case pcOnline, gpu, gpuMetrics, ageSeconds, stale, available }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            pcOnline = (try? c.decode(Bool.self, forKey: .pcOnline)) ?? false
            // Der Worker meldet den GPU-Namen; unbekannte Formen werden ignoriert.
            gpu = try? c.decodeIfPresent(String.self, forKey: .gpu)
            gpuMetrics = try? c.decodeIfPresent(GPUMetrics.self, forKey: .gpuMetrics)
            ageSeconds = try? c.decodeIfPresent(Double.self, forKey: .ageSeconds)
            stale = try? c.decodeIfPresent(Bool.self, forKey: .stale)
            available = try? c.decodeIfPresent(Bool.self, forKey: .available)
        }
    }

    public struct PCStatus: Decodable, Sendable, Hashable {
        public var pcOnline: Bool
        public var maintenance: Bool?
    }

    struct JobsResponse: Decodable, Sendable { var jobs: [Job] }
    struct UploadSnapshot: Decodable, Sendable { var uploadId: String; var offset: Int64 }
    struct JobCreated: Decodable, Sendable { var jobId: String }
    struct OK: Decodable, Sendable { var ok: Bool? }

    struct UploadStartBody: Encodable, Sendable { var filename: String; var size: Int64 }

    struct JobBody: Encodable, Sendable {
        var upload_id: String
        var media_type: String
        var scale: Int
        var face_restore: Bool
        var quality_mode: String
        var model: String
        var output_format: String
        var codec: String
    }

    static let pcStatus = Endpoint<PCStatus>(.get, "\(base)/pc/status")
    static let gpu = Endpoint<GPUStatus>(.get, "\(base)/gpu")
    static let jobs = Endpoint<JobsResponse>(.get, "\(base)/jobs")

    static func startUpload(filename: String, size: Int64) throws -> Endpoint<UploadSnapshot> {
        try .json(.post, "\(base)/uploads/start", body: UploadStartBody(filename: filename, size: size))
    }

    /// Chunk mit `Content-Range: bytes start-end/total`; `start` muss dem Server-Offset entsprechen.
    static func chunk(uploadID: String, offset: Int64, data: Data, total: Int64) -> Endpoint<UploadSnapshot> {
        Endpoint(.put, "\(base)/uploads/\(uploadID)/chunk", body: data, contentType: "application/octet-stream",
                 headers: ["Content-Range": contentRange(offset: offset, length: Int64(data.count), total: total)])
    }

    public static func contentRange(offset: Int64, length: Int64, total: Int64) -> String {
        "bytes \(offset)-\(offset + length - 1)/\(total)"
    }

    static func completeUpload(_ id: String) -> Endpoint<UploadSnapshot> { Endpoint(.post, "\(base)/uploads/\(id)/complete") }
    static func cancelUpload(_ id: String) -> Endpoint<OK> { Endpoint(.delete, "\(base)/uploads/\(id)") }

    static func createJob(uploadID: String, mediaType: MediaType, options: Options) throws -> Endpoint<JobCreated> {
        try .json(.post, "\(base)/jobs", body: JobBody(
            upload_id: uploadID, media_type: mediaType.rawValue, scale: options.scale,
            face_restore: options.faceRestore, quality_mode: options.qualityMode.rawValue,
            model: options.model.rawValue, output_format: options.outputFormat.rawValue, codec: options.codec.rawValue))
    }

    static func pause(_ id: String) -> Endpoint<OK> { Endpoint(.post, "\(base)/jobs/\(id)/pause") }
    static func resume(_ id: String) -> Endpoint<OK> { Endpoint(.post, "\(base)/jobs/\(id)/resume") }
    static func delete(_ id: String) -> Endpoint<OK> { Endpoint(.delete, "\(base)/jobs/\(id)") }
    static func downloadPath(_ id: String) -> String { "\(base)/jobs/\(id)/download" }
    static func previewPath(_ id: String, after: Bool) -> String { "\(base)/jobs/\(id)/preview/\(after ? "after" : "before")" }

    /// Erkennt Foto/Video an der Dateiendung (der Dienst verlangt die Angabe beim Auftrag).
    public static func mediaType(forFilename name: String) -> MediaType? {
        let ext = (name as NSString).pathExtension.lowercased()
        if ["jpg", "jpeg", "png", "webp", "heic", "heif", "bmp", "tif", "tiff", "gif"].contains(ext) { return .photo }
        if ["mp4", "mov", "m4v", "mkv", "webm", "avi"].contains(ext) { return .video }
        return nil
    }
}
