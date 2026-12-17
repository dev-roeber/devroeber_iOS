import Foundation

/// Was geteilt wurde und welche Ziele dafür in Frage kommen (Ausbauidee 7). Ohne UI, unter Linux testbar.
public struct ShareContent: Sendable, Equatable {
    public enum Kind: String, Sendable { case image, video, audio, other }

    public struct File: Sendable, Equatable, Identifiable {
        public var url: URL
        public var kind: Kind
        public var id: URL { url }
        public init(url: URL, kind: Kind) { self.url = url; self.kind = kind }
    }

    public enum Target: String, Sendable, CaseIterable, Identifiable {
        case filesharing, upscaler, diktat, ytdlVideo, ytdlAudio
        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .filesharing: "Filesharing-Link"
            case .upscaler: "Hochskalieren (Upscaler)"
            case .diktat: "Transkribieren (Diktat)"
            case .ytdlVideo: "Video laden (ytdl)"
            case .ytdlAudio: "Audio laden (ytdl, MP3)"
            }
        }

        public var detail: String {
            switch self {
            case .filesharing: "Hochladen, Link 7 Tage gültig, landet in der Zwischenablage"
            case .upscaler: "4×, Qualität, Auftrag im Upscaler"
            case .diktat: "Deutsch, Sprecher erkennen, Auftrag im Diktat"
            case .ytdlVideo: "Auftrag in ytdl starten"
            case .ytdlAudio: "Auftrag in ytdl starten"
            }
        }

        public var systemImage: String {
            switch self {
            case .filesharing: "link"
            case .upscaler: "arrow.up.left.and.arrow.down.right"
            case .diktat: "waveform"
            case .ytdlVideo: "film"
            case .ytdlAudio: "music.note"
            }
        }
    }

    public var webURL: URL?
    public var files: [File]

    public init(webURL: URL? = nil, files: [File] = []) {
        self.webURL = webURL
        self.files = files
    }

    public var isEmpty: Bool { webURL == nil && files.isEmpty }

    /// Ziele in sinnvoller Reihenfolge: Dateien zuerst Filesharing, dann je nach Art Upscaler/Diktat;
    /// eine Webadresse (ohne Dateien) geht an ytdl.
    public var targets: [Target] {
        if files.isEmpty {
            return webURL == nil ? [] : [.ytdlVideo, .ytdlAudio]
        }
        var result: [Target] = [.filesharing]
        if files.allSatisfy({ $0.kind == .image || $0.kind == .video }) { result.append(.upscaler) }
        if files.allSatisfy({ $0.kind == .audio || $0.kind == .video }) { result.append(.diktat) }
        return result
    }

    /// Art aus der Dateiendung (Fallback, wenn der Typ des Anbieters fehlt).
    public static func kind(forExtension ext: String) -> Kind {
        switch ext.lowercased() {
        case "jpg", "jpeg", "png", "heic", "heif", "webp", "gif", "tif", "tiff", "bmp": .image
        case "mov", "mp4", "m4v", "mkv", "webm", "avi": .video
        case "m4a", "mp3", "wav", "aac", "caf", "flac", "ogg", "opus", "aiff": .audio
        default: .other
        }
    }

    /// Nur http(s)-Adressen gehen an ytdl.
    public static func isWebURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    /// Text für die Zwischenablage: ein Link pro Zeile.
    public static func clipboardText(_ links: [String]) -> String { links.joined(separator: "\n") }
}
