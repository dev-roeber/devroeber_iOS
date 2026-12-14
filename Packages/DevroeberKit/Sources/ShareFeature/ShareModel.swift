#if canImport(UIKit) && os(iOS)
import Foundation
import Observation
import UIKit
import UniformTypeIdentifiers
import Core
import ToolFilesharing
import ToolYtdl
import ToolUpscaler
import ToolDiktat

/// Zustand der Teilen-Erweiterung: Inhalt einlesen, Ziel wählen, hochladen bzw. Auftrag starten.
/// Anmeldung über die gemeinsame Schlüsselbund-Gruppe (wie das Widget), Sitzung per stiller Anmeldung.
@MainActor
@Observable
public final class ShareModel {
    public enum Phase: Equatable {
        case loading
        case ready
        case needsLogin
        case running(String)
        case done(String, links: [String])
        case failed(String)
    }

    public private(set) var phase: Phase = .loading
    public private(set) var content = ShareContent()
    public private(set) var fraction: Double?

    let api: APIClient
    @ObservationIgnored private var tempFiles: [URL] = []

    public init() {
        let environment = ServerEnvironment.production
        api = APIClient(environment: environment,
                        credentials: KeychainCredentialStore(environment: environment,
                                                             accessGroup: KeychainCredentialStore.sharedAccessGroup))
    }

    public var isBusy: Bool { if case .running = phase { true } else { false } }

    public func load(_ items: [NSExtensionItem]) async {
        guard api.hasStoredCredentials else {
            phase = .needsLogin
            return
        }
        let loaded = await ShareLoader.content(from: items)
        tempFiles = loaded.files.map(\.url)
        content = loaded
        phase = loaded.isEmpty ? .failed("Dieser Inhalt wird nicht unterstützt (Link, Foto, Video, Audio oder Datei).") : .ready
    }

    public func run(_ target: ShareContent.Target) async {
        fraction = nil
        do {
            switch target {
            case .ytdlVideo, .ytdlAudio:
                guard let url = content.webURL else { return }
                phase = .running("ytdl-Auftrag wird gestartet …")
                _ = try await api.send(YtdlAPI.startJob(url: url.absoluteString, mode: target == .ytdlAudio ? .mp3 : .video,
                                                        quality: nil, playlist: false))
                phase = .done("ytdl lädt. Den Fortschritt siehst du in der App.", links: [])
            case .filesharing:
                var links: [String] = []
                for (index, file) in content.files.enumerated() {
                    phase = .running(progressLabel("Hochladen", index: index))
                    let total = Double(Self.size(of: file.url))
                    let link = try await FilesharingAPI.upload(api: api, fileAt: file.url, retentionDays: 7,
                                                               maxDownloads: nil) { [weak self] sent in
                        await self?.setFraction(total > 0 ? Double(sent) / total : nil)
                    }
                    links.append(link)
                }
                UIPasteboard.general.string = ShareContent.clipboardText(links)
                phase = .done(links.count == 1 ? "Link kopiert." : "\(links.count) Links kopiert.", links: links)
            case .upscaler:
                for (index, file) in content.files.enumerated() {
                    phase = .running(progressLabel("Upscaler", index: index))
                    let url = UpscalerModel.convertHEICIfNeeded(file.url) ?? file.url
                    guard let mediaType = UpscalerAPI.mediaType(forFilename: url.lastPathComponent) else {
                        throw APIError.transport("\(file.url.lastPathComponent): Dateityp wird nicht unterstützt.")
                    }
                    let total = Double(Self.size(of: url))
                    try await UpscalerAPI.upload(api: api, fileAt: url, mediaType: mediaType, options: UpscalerAPI.Options(),
                                                 progress: { [weak self] sent in
                                                     await self?.setFraction(total > 0 ? Double(sent) / total : nil)
                                                 })
                }
                phase = .done("Upscaler-Auftrag angelegt. Den Fortschritt siehst du in der App.", links: [])
            case .diktat:
                for (index, file) in content.files.enumerated() {
                    phase = .running(progressLabel("Diktat-Upload", index: index))
                    try await DiktatAPI.uploadFile(api: api, fileAt: file.url, speakers: "auto", language: "de")
                }
                phase = .done("Diktat transkribiert im Hintergrund. Den Text findest du in der App.", links: [])
            }
        } catch {
            phase = .failed(error.localizedDescription)
        }
        fraction = nil
    }

    public func copy(_ links: [String]) {
        UIPasteboard.general.string = ShareContent.clipboardText(links)
    }

    /// Kopien der geteilten Dateien wieder entfernen.
    public func cleanUp() {
        for url in tempFiles { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        tempFiles = []
    }

    private func setFraction(_ value: Double?) { fraction = value }

    private func progressLabel(_ action: String, index: Int) -> String {
        content.files.count > 1 ? "\(action) \(index + 1)/\(content.files.count) …" : "\(action) …"
    }

    nonisolated static func size(of url: URL) -> Int64 {
        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { Int64($0) } ?? 0
    }
}

/// Liest die Anhänge des Teilen-Blatts: Dateien werden in einen eigenen Temp-Ordner kopiert
/// (die Originale gelten nur während des Rückrufs), Webadressen werden übernommen.
@MainActor
enum ShareLoader {
    static func content(from items: [NSExtensionItem]) async -> ShareContent {
        var content = ShareContent()
        for provider in items.flatMap({ $0.attachments ?? [] }) {
            if let file = await file(from: provider) {
                content.files.append(file)
            } else if content.webURL == nil, let url = await webURL(from: provider) {
                content.webURL = url
            }
        }
        return content
    }

    private static let fileTypes: [UTType] = [.movie, .image, .audio, .pdf, .data]

    private static func file(from provider: NSItemProvider) async -> ShareContent.File? {
        // Eine reine Webadresse ist keine Datei.
        let registered = provider.registeredContentTypes
        if registered.contains(where: { $0.conforms(to: .url) && !$0.conforms(to: .fileURL) }),
           !registered.contains(where: { $0.conforms(to: .image) || $0.conforms(to: .movie) || $0.conforms(to: .audio) }) {
            return nil
        }
        guard let type = fileTypes.lazy.compactMap({ wanted in registered.first { $0.conforms(to: wanted) } }).first else {
            return nil
        }
        let kind: ShareContent.Kind = type.conforms(to: .movie) ? .video
            : type.conforms(to: .image) ? .image
            : type.conforms(to: .audio) ? .audio : .other
        return await withCheckedContinuation { continuation in
            _ = provider.loadFileRepresentation(for: type, openInPlace: false) { url, _, _ in
                guard let url else { continuation.resume(returning: nil); return }
                let folder = FileManager.default.temporaryDirectory
                    .appendingPathComponent("share-\(UUID().uuidString)", isDirectory: true)
                let target = folder.appendingPathComponent(url.lastPathComponent)
                do {
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    try FileManager.default.copyItem(at: url, to: target)
                    let finalKind = kind == .other ? ShareContent.kind(forExtension: target.pathExtension) : kind
                    continuation.resume(returning: ShareContent.File(url: target, kind: finalKind))
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    private static func webURL(from provider: NSItemProvider) async -> URL? {
        if provider.canLoadObject(ofClass: URL.self) {
            let url: URL? = await withCheckedContinuation { continuation in
                _ = provider.loadObject(ofClass: URL.self) { url, _ in continuation.resume(returning: url) }
            }
            if let url, ShareContent.isWebURL(url) { return url }
        }
        // Manche Apps teilen Links als Text.
        if provider.canLoadObject(ofClass: String.self) {
            let text: String? = await withCheckedContinuation { continuation in
                _ = provider.loadObject(ofClass: String.self) { text, _ in continuation.resume(returning: text) }
            }
            if let text, let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
               ShareContent.isWebURL(url) { return url }
        }
        return nil
    }
}
#endif
