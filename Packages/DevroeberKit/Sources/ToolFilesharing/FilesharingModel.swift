import Foundation
import Core
import Observation
#if canImport(SwiftUI)
import SwiftUI
#endif

/// Zustand des nativen Filesharing-Moduls: Links, Empfangslinks, Inbox und laufende Uploads.
@MainActor
@Observable
public final class FilesharingModel {
    public struct Upload: Identifiable, Hashable {
        public enum Phase: Hashable {
            case running
            case done(url: String)
            case failed(String)
        }

        public let id = UUID()
        public var filename: String
        public var size: Int64
        public var sentBytes: Int64 = 0
        public var phase: Phase = .running

        public var progress: Double { size > 0 ? Double(sentBytes) / Double(size) : 0 }
    }

    /// Aufbewahrung beim Senden (Tage, -1 = unbegrenzt), Werte wie in der Weboberfläche wählbar.
    public static let retentionChoices: [(label: String, days: Double)] = [
        ("1 Tag", 1), ("7 Tage", 7), ("30 Tage", 30), ("Unbegrenzt", -1),
    ]

    public private(set) var sendLinks: [FilesharingAPI.SendLink] = []
    public private(set) var receiveLinks: [FilesharingAPI.ReceiveLink] = []
    public private(set) var inbox: [FilesharingAPI.InboxFile] = []
    /// nil = Server liefert keine Belegung (älterer Stand oder Fehler).
    public private(set) var quota: FilesharingAPI.Quota?
    public private(set) var uploads: [Upload] = []
    public private(set) var isLoading = false
    public private(set) var loadedOnce = false
    public var errorText: String?

    let api: APIClient

    public init(api: APIClient) {
        self.api = api
    }

    public func reload() async {
        isLoading = true
        defer { isLoading = false; loadedOnce = true }
        do {
            async let send = api.send(FilesharingAPI.sendLinks())
            async let receive = api.send(FilesharingAPI.receiveLinks())
            async let files = api.send(FilesharingAPI.inbox())
            sendLinks = try await send.links
            receiveLinks = try await receive.links
            inbox = try await files.files
            errorText = nil
        } catch {
            errorText = error.localizedDescription
        }
        quota = try? await api.send(FilesharingAPI.quota())
    }

    // MARK: Senden

    /// Lädt eine Datei in 8-MiB-Stücken hoch (Größe gibt der Server vor) und erzeugt einen Download-Link.
    public func send(fileAt url: URL, retentionDays: Double, maxDownloads: Int?) async {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let filename = url.lastPathComponent
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { Int64($0) } ?? 0
        let upload = Upload(filename: filename, size: size)
        uploads.insert(upload, at: 0)
        let localID = upload.id
        // Kein Capture einer lokalen `var` in Closures: im Release-Build (-O) meldet Swift 6 sonst
        // „sending 'upload' risks causing data races“.
        func update(_ change: (inout Upload) -> Void) {
            guard let index = uploads.firstIndex(where: { $0.id == localID }) else { return }
            change(&uploads[index])
        }

        guard size > 0 else {
            update { $0.phase = .failed("Leere Datei kann nicht gesendet werden.") }
            return
        }

        var uploadID: String?
        do {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?
                .timeIntervalSince1970 ?? 0
            let start = try await api.send(FilesharingAPI.startUpload(.init(
                filename: filename, size_bytes: size, expires_in_days: retentionDays,
                max_downloads: maxDownloads, resume_key: "ios:\(filename):\(size):\(Int(modified))")))
            uploadID = start.uploadId
            let done = Set(start.receivedChunks)
            let count = FilesharingAPI.chunkCount(size: size, chunkSize: start.chunkSize)
            for index in 0..<count {
                let range = FilesharingAPI.chunkRange(index: index, size: size, chunkSize: start.chunkSize)
                if !done.contains(index) {
                    try handle.seek(toOffset: UInt64(range.lowerBound))
                    let data = try handle.read(upToCount: Int(range.count)) ?? Data()
                    _ = try await api.send(FilesharingAPI.chunk(uploadID: start.uploadId, index: index, data: data))
                }
                update { $0.sentBytes = range.upperBound }
            }
            let result = try await api.send(FilesharingAPI.completeUpload(start.uploadId))
            update { $0.phase = .done(url: result.url) }
            await reload()
        } catch {
            if let uploadID { _ = try? await api.send(FilesharingAPI.cancelUpload(uploadID)) }
            update { $0.phase = .failed(error.localizedDescription) }
        }
    }

    public func dismissUpload(_ upload: Upload) {
        uploads.removeAll { $0.id == upload.id }
    }

    public func delete(_ link: FilesharingAPI.SendLink) async {
        await perform { _ = try await self.api.send(FilesharingAPI.deleteSendLink(link.id)) }
    }

    // MARK: Empfangen

    public func createReceiveLink(label: String, days: Double, maxUses: Int) async -> String? {
        do {
            let created = try await api.send(FilesharingAPI.createReceiveLink(.init(
                label: label.isEmpty ? nil : label, expires_in_days: days, max_uses: maxUses)))
            await reload()
            return created.url
        } catch {
            errorText = error.localizedDescription
            return nil
        }
    }

    public func delete(_ link: FilesharingAPI.ReceiveLink) async {
        await perform { _ = try await self.api.send(FilesharingAPI.deleteReceiveLink(link.id)) }
    }

    public func delete(_ file: FilesharingAPI.InboxFile) async {
        await perform { _ = try await self.api.send(FilesharingAPI.deleteInboxFile(file.id)) }
    }

    /// Lädt eine empfangene Datei in einen temporären Ordner (für Teilen/Vorschau).
    public func download(_ file: FilesharingAPI.InboxFile) async -> URL? {
        do {
            let (data, response) = try await api.sendRaw(
                Endpoint<FilesharingAPI.OK>(.get, FilesharingAPI.inboxDownloadPath(file.id)))
            guard (200..<300).contains(response.statusCode) else {
                errorText = "Download fehlgeschlagen (HTTP \(response.statusCode))."
                return nil
            }
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let target = folder.appendingPathComponent(file.filename)
            try data.write(to: target)
            return target
        } catch {
            errorText = error.localizedDescription
            return nil
        }
    }

    private func perform(_ action: @escaping () async throws -> Void) async {
        do {
            try await action()
            await reload()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
