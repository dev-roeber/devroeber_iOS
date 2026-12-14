import Foundation
import Observation
import Core
#if canImport(UIKit)
import UIKit
#endif

/// Zustand des nativen Upscaler-Moduls: Aufträge, GPU-PC-Status, Uploads und Live-Abfrage.
/// Der Dienst hat keinen WebSocket; solange etwas läuft, wird alle 2 s abgefragt, sonst alle 10 s.
@MainActor
@Observable
public final class UpscalerModel {
    public struct Upload: Identifiable, Hashable {
        public enum Phase: Hashable { case uploading, creating, failed(String) }
        public let id = UUID()
        public var filename: String
        public var size: Int64
        public var sentBytes: Int64 = 0
        public var phase: Phase = .uploading
        public var progress: Double { size > 0 ? Double(sentBytes) / Double(size) : 0 }
    }

    public private(set) var jobs: [UpscalerAPI.Job] = []
    public private(set) var gpu: UpscalerAPI.GPUStatus?
    public private(set) var maintenance = false
    public private(set) var uploads: [Upload] = []
    public private(set) var loadedOnce = false
    public private(set) var previews: [String: Data] = [:]
    public var errorText: String?

    let api: APIClient
    @ObservationIgnored private var pollTask: Task<Void, Never>?

    public init(api: APIClient) {
        self.api = api
    }

    public var hasActiveJobs: Bool { jobs.contains { $0.isActive } || !uploads.isEmpty }

    public func reload() async {
        do {
            async let list = api.send(UpscalerAPI.jobs)
            async let pc = api.send(UpscalerAPI.pcStatus)
            jobs = try await list.jobs
            maintenance = (try? await pc)?.maintenance ?? false
            errorText = nil
        } catch {
            errorText = error.localizedDescription
        }
        gpu = try? await api.send(UpscalerAPI.gpu)
        loadedOnce = true
        await loadMissingPreviews()
    }

    // MARK: Live

    public func startLive() {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                let busy = self?.hasActiveJobs ?? false
                try? await Task.sleep(for: .seconds(busy ? 2 : 10))
                guard let self, !Task.isCancelled else { return }
                await self.reload()
            }
        }
    }

    public func stopLive() {
        pollTask?.cancel()
        pollTask = nil
    }

    // MARK: Neuer Auftrag

    /// Lädt die Datei in 8-MiB-Stücken hoch (Content-Range, sequenziell) und legt den Auftrag an.
    public func submit(fileAt original: URL, options: UpscalerAPI.Options) async {
        let scoped = original.startAccessingSecurityScopedResource()
        defer { if scoped { original.stopAccessingSecurityScopedResource() } }

        let upload = Upload(filename: original.lastPathComponent, size: 0)
        uploads.insert(upload, at: 0)
        let localID = upload.id
        // Keine lokale `var` in Closures (Release-Build -O meldet sonst ein mögliches Datenrennen).
        func update(_ change: (inout Upload) -> Void) {
            guard let index = uploads.firstIndex(where: { $0.id == localID }) else { return }
            change(&uploads[index])
        }

        let url = Self.convertHEICIfNeeded(original) ?? original
        guard let mediaType = UpscalerAPI.mediaType(forFilename: url.lastPathComponent) else {
            update { $0.phase = .failed("Dateityp wird nicht unterstützt (Foto oder Video wählen).") }
            return
        }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { Int64($0) } ?? 0
        update { $0.size = size; $0.filename = url.lastPathComponent }
        guard size > 0 else {
            update { $0.phase = .failed("Leere Datei.") }
            return
        }

        do {
            try await UpscalerAPI.upload(api: api, fileAt: url, mediaType: mediaType, options: options,
                                         progress: { [weak self] sent in await self?.setSent(sent, for: localID) },
                                         onCreating: { [weak self] in await self?.setCreating(localID) })
            uploads.removeAll { $0.id == localID }
            await reload()
            startLive()
        } catch {
            update { $0.phase = .failed(error.localizedDescription) }
        }
    }

    private func setSent(_ sent: Int64, for id: Upload.ID) {
        guard let index = uploads.firstIndex(where: { $0.id == id }) else { return }
        uploads[index].sentBytes = sent
    }

    private func setCreating(_ id: Upload.ID) {
        guard let index = uploads.firstIndex(where: { $0.id == id }) else { return }
        uploads[index].phase = .creating
    }

    public func dismiss(_ upload: Upload) {
        uploads.removeAll { $0.id == upload.id }
    }

    // MARK: Steuerung

    public func pause(_ job: UpscalerAPI.Job) async { await perform { _ = try await self.api.send(UpscalerAPI.pause(job.id)) } }
    public func resume(_ job: UpscalerAPI.Job) async { await perform { _ = try await self.api.send(UpscalerAPI.resume(job.id)) } }
    public func delete(_ job: UpscalerAPI.Job) async {
        await perform { _ = try await self.api.send(UpscalerAPI.delete(job.id)) }
        previews[job.id + "-before"] = nil
        previews[job.id + "-after"] = nil
    }

    /// Lädt das Ergebnis als Datei (gestreamt, nicht im Speicher) in einen temporären Ordner.
    /// Vorher wird die Session per Statusabfrage aufgefrischt (stille Neuanmeldung bei 401).
    public func download(_ job: UpscalerAPI.Job) async -> URL? {
        do {
            _ = try await api.send(UpscalerAPI.pcStatus)
            let request = URLRequest(url: api.environment.url(for: UpscalerAPI.downloadPath(job.id)))
            let (temp, response) = try await URLSession.shared.download(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                errorText = "Download fehlgeschlagen (HTTP \(code))."
                return nil
            }
            let name = http.suggestedFilename ?? "upscaled-\(job.filename)"
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let target = folder.appendingPathComponent(name)
            try FileManager.default.moveItem(at: temp, to: target)
            return target
        } catch {
            errorText = error.localizedDescription
            return nil
        }
    }

    public func preview(_ job: UpscalerAPI.Job, after: Bool) -> Data? {
        previews[job.id + (after ? "-after" : "-before")]
    }

    private func loadMissingPreviews() async {
        for job in jobs.prefix(20) {
            for after in [false, true] {
                let key = job.id + (after ? "-after" : "-before")
                let available = after ? job.previewAfter == true : job.previewBefore == true
                guard available, previews[key] == nil else { continue }
                if let (data, response) = try? await api.sendRaw(
                    Endpoint<UpscalerAPI.OK>(.get, UpscalerAPI.previewPath(job.id, after: after))),
                   (200..<300).contains(response.statusCode) {
                    previews[key] = data
                }
            }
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

    /// HEIC/HEIF (iPhone-Standard) wandelt die App vorab in JPEG um, weil der Dienst Fotos mit Pillow öffnet.
    public static func convertHEICIfNeeded(_ url: URL) -> URL? {
        #if canImport(UIKit)
        let ext = url.pathExtension.lowercased()
        guard ext == "heic" || ext == "heif",
              let image = UIImage(contentsOfFile: url.path),
              let data = image.jpegData(compressionQuality: 0.95) else { return nil }
        let target = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + "-" + url.deletingPathExtension().lastPathComponent + ".jpg")
        return (try? data.write(to: target)) != nil ? target : nil
        #else
        return nil
        #endif
    }
}
