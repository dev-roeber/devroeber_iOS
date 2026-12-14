import Foundation
import Core

extension FilesharingAPI {
    /// Lädt eine Datei in Stücken hoch (Größe gibt der Server vor) und gibt den Download-Link zurück.
    /// Genutzt von der Filesharing-Seite und der Teilen-Erweiterung. Bei Fehlern wird der Upload verworfen.
    /// - Parameter progress: gesendete Bytes nach jedem Stück.
    public static func upload(api: APIClient, fileAt url: URL, retentionDays: Double, maxDownloads: Int?,
                              progress: @escaping @Sendable (Int64) async -> Void = { _ in }) async throws -> String {
        let filename = url.lastPathComponent
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { Int64($0) } ?? 0
        guard size > 0 else { throw APIError.transport("Leere Datei kann nicht gesendet werden.") }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?
            .timeIntervalSince1970 ?? 0
        let start = try await api.send(startUpload(.init(
            filename: filename, size_bytes: size, expires_in_days: retentionDays,
            max_downloads: maxDownloads, resume_key: "ios:\(filename):\(size):\(Int(modified))")))
        do {
            let done = Set(start.receivedChunks)
            let count = chunkCount(size: size, chunkSize: start.chunkSize)
            for index in 0..<count {
                let range = chunkRange(index: index, size: size, chunkSize: start.chunkSize)
                if !done.contains(index) {
                    try handle.seek(toOffset: UInt64(range.lowerBound))
                    let data = try handle.read(upToCount: Int(range.count)) ?? Data()
                    _ = try await api.send(chunk(uploadID: start.uploadId, index: index, data: data))
                }
                await progress(range.upperBound)
            }
            return try await api.send(completeUpload(start.uploadId)).url
        } catch {
            _ = try? await api.send(cancelUpload(start.uploadId))
            throw error
        }
    }
}
