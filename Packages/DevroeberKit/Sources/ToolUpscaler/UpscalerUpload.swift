import Foundation
import Core

extension UpscalerAPI {
    /// Lädt eine Datei hoch (Content-Range, sequenziell), schließt den Upload ab und legt den Auftrag an.
    /// Genutzt von der Upscaler-Seite und der Teilen-Erweiterung. Bei Fehlern wird der Upload verworfen.
    /// - Parameter progress: gesendete Bytes nach jedem Stück; `onCreating` vor dem Anlegen des Auftrags.
    public static func upload(api: APIClient, fileAt url: URL, mediaType: MediaType, options: Options,
                              progress: @escaping @Sendable (Int64) async -> Void = { _ in },
                              onCreating: @escaping @Sendable () async -> Void = {}) async throws {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { Int64($0) } ?? 0
        guard size > 0 else { throw APIError.transport("Leere Datei.") }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let start = try await api.send(startUpload(filename: url.lastPathComponent, size: size))
        do {
            var offset = start.offset
            while offset < size {
                try handle.seek(toOffset: UInt64(offset))
                let length = Int(min(chunkSize, size - offset))
                let data = try handle.read(upToCount: length) ?? Data()
                guard !data.isEmpty else { throw APIError.transport("Datei konnte nicht gelesen werden.") }
                let snapshot = try await api.send(chunk(uploadID: start.uploadId, offset: offset, data: data, total: size))
                offset = snapshot.offset
                await progress(offset)
            }
            _ = try await api.send(completeUpload(start.uploadId))
            await onCreating()
            _ = try await api.send(createJob(uploadID: start.uploadId, mediaType: mediaType, options: options))
        } catch {
            _ = try? await api.send(cancelUpload(start.uploadId))
            throw error
        }
    }
}
