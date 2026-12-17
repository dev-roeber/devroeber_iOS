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

        do {
            let link = try await FilesharingAPI.upload(api: api, fileAt: url, retentionDays: retentionDays,
                                                       maxDownloads: maxDownloads) { [weak self] sent in
                await self?.setSent(sent, for: localID)
            }
            update { $0.phase = .done(url: link) }
            await reload()
        } catch {
            update { $0.phase = .failed(error.localizedDescription) }
        }
    }

    private func setSent(_ sent: Int64, for id: Upload.ID) {
        guard let index = uploads.firstIndex(where: { $0.id == id }) else { return }
        uploads[index].sentBytes = sent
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
