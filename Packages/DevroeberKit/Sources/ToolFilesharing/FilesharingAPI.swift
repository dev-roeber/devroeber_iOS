import Foundation
import Core

/// Filesharing-API (Dienst `services/filesharing/server.py`, hinter Caddy unter `/filesharing/`).
/// Zugriff mit der Dashboard-Session (`require_access`), keine Same-Origin-Prüfung.
public enum FilesharingAPI {
    static let base = "/filesharing/api"

    public struct SendLink: Decodable, Sendable, Identifiable, Hashable {
        public var id: Int
        public var token: String
        public var filename: String
        public var sizeBytes: Int64
        public var createdBy: String?
        public var createdAt: Double
        /// Unix-Zeit; -1 = unbegrenzt.
        public var expiresAt: Double
        /// 0 = unbegrenzt.
        public var maxDownloads: Int
        public var downloadCount: Int
        public var url: String
        public var expired: Bool
    }

    public struct ReceiveLink: Decodable, Sendable, Identifiable, Hashable {
        public var id: Int
        public var token: String
        public var label: String?
        public var createdBy: String?
        public var createdAt: Double
        public var expiresAt: Double
        public var maxUses: Int
        public var useCount: Int
        public var maxSizeBytes: Int64
        public var retentionDays: Double
        public var url: String
        public var expired: Bool
    }

    public struct InboxFile: Decodable, Sendable, Identifiable, Hashable {
        public var id: Int
        public var filename: String
        public var sizeBytes: Int64
        public var uploadedAt: Double
        public var receiveLinkId: Int
        public var label: String?
        public var expiresAt: Double
        public var expired: Bool
    }

    struct SendLinksResponse: Decodable, Sendable { var links: [SendLink] }
    struct ReceiveLinksResponse: Decodable, Sendable { var links: [ReceiveLink] }
    struct InboxResponse: Decodable, Sendable { var files: [InboxFile] }

    struct UploadStartBody: Encodable, Sendable {
        var filename: String
        var size_bytes: Int64
        var expires_in_days: Double?
        var max_downloads: Int?
        var resume_key: String?
    }

    struct UploadStartResponse: Decodable, Sendable {
        var uploadId: String
        var chunkSize: Int
        var receivedChunks: [Int]
    }

    struct UploadCompleteResponse: Decodable, Sendable {
        var token: String
        var url: String
    }

    struct ReceiveLinkBody: Encodable, Sendable {
        var label: String?
        var expires_in_days: Double?
        var max_uses: Int?
    }

    public struct CreatedReceiveLink: Decodable, Sendable {
        public var id: Int
        public var token: String
        public var url: String
    }

    struct OK: Decodable, Sendable { var ok: Bool? }

    /// `GET /api/quota` (seit 2026-12-13): Belegung des Dienstes und freier Platz auf dem Datenträger.
    public struct Quota: Decodable, Sendable, Equatable {
        public var usedBytes: Int64
        public var reservedBytes: Int64
        public var limitBytes: Int64
        public var maxFileBytes: Int64
        public var diskFreeBytes: Int64

        public init(usedBytes: Int64, reservedBytes: Int64, limitBytes: Int64, maxFileBytes: Int64, diskFreeBytes: Int64) {
            self.usedBytes = usedBytes
            self.reservedBytes = reservedBytes
            self.limitBytes = limitBytes
            self.maxFileBytes = maxFileBytes
            self.diskFreeBytes = diskFreeBytes
        }

        /// Anteil belegt + reserviert am Limit, 0…1.
        public var fraction: Double {
            guard limitBytes > 0 else { return 0 }
            return min(max(Double(usedBytes + reservedBytes) / Double(limitBytes), 0), 1)
        }
    }

    static func quota() -> Endpoint<Quota> { Endpoint(.get, "\(base)/quota") }

    static func sendLinks() -> Endpoint<SendLinksResponse> { Endpoint(.get, "\(base)/send/links") }
    static func deleteSendLink(_ id: Int) -> Endpoint<OK> { Endpoint(.delete, "\(base)/send/links/\(id)") }
    static func receiveLinks() -> Endpoint<ReceiveLinksResponse> { Endpoint(.get, "\(base)/receive/links") }
    static func deleteReceiveLink(_ id: Int) -> Endpoint<OK> { Endpoint(.delete, "\(base)/receive/links/\(id)") }
    static func inbox() -> Endpoint<InboxResponse> { Endpoint(.get, "\(base)/receive/inbox") }
    static func deleteInboxFile(_ id: Int) -> Endpoint<OK> { Endpoint(.delete, "\(base)/receive/inbox/\(id)") }
    static func inboxDownloadPath(_ id: Int) -> String { "\(base)/receive/inbox/\(id)/download" }

    static func startUpload(_ body: UploadStartBody) throws -> Endpoint<UploadStartResponse> {
        try .json(.post, "\(base)/send/upload/start", body: body)
    }

    static func chunk(uploadID: String, index: Int, data: Data) -> Endpoint<OK> {
        Endpoint(.put, "\(base)/send/upload/\(uploadID)/chunk?index=\(index)", body: data,
                 contentType: "application/octet-stream")
    }

    static func completeUpload(_ uploadID: String) -> Endpoint<UploadCompleteResponse> {
        Endpoint(.post, "\(base)/send/upload/\(uploadID)/complete")
    }

    static func cancelUpload(_ uploadID: String) -> Endpoint<OK> {
        Endpoint(.delete, "\(base)/send/upload/\(uploadID)")
    }

    static func createReceiveLink(_ body: ReceiveLinkBody) throws -> Endpoint<CreatedReceiveLink> {
        try .json(.post, "\(base)/receive/links", body: body)
    }

    /// Chunk-Anzahl wie im Dienst (`_chunk_count`): letzte Chunk ist der Rest.
    public static func chunkCount(size: Int64, chunkSize: Int) -> Int {
        guard size > 0, chunkSize > 0 else { return 0 }
        return Int((size + Int64(chunkSize) - 1) / Int64(chunkSize))
    }

    /// Byte-Bereich eines Chunks.
    public static func chunkRange(index: Int, size: Int64, chunkSize: Int) -> Range<Int64> {
        let start = Int64(index) * Int64(chunkSize)
        return start..<min(start + Int64(chunkSize), size)
    }
}
