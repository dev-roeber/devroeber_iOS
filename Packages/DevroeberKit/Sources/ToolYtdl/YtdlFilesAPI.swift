import Foundation
import Core

/// Datei-Browser und Cookie-Status von ytdl (`/api/files*`, `/api/cookies/status`, Design 4.1 und 4.3).
public enum YtdlFilesAPI {
    public struct Root: Decodable, Sendable, Identifiable, Hashable {
        public var id: String
        public var label: String
        public var exists: Bool?
        public var free: Double?
        public var total: Double?
        public var used: Double?
    }

    struct RootsResponse: Decodable, Sendable { var roots: [Root] }

    public struct Item: Decodable, Sendable, Identifiable, Hashable {
        /// Pfad relativ zur Wurzel.
        public var id: String
        public var name: String
        public var kind: String
        public var size: Double?
        public var modified: Double?
        public var mime: String?
        public var isFolder: Bool { kind == "dir" }
    }

    public struct Listing: Decodable, Sendable {
        public var label: String?
        public var path: String?
        public var items: [Item]
        public var total: Int?
        public var free: Double?
        public var used: Double?
        public var capacity: Double?
    }

    public struct CookiePlatform: Decodable, Sendable, Hashable {
        public var source: String?
        public var expiresOn: String?
        public var note: String?
    }

    public struct CookieStatus: Decodable, Sendable {
        public var platforms: [String: CookiePlatform]
    }

    static let base = "/ytdl/api"

    static let roots = Endpoint<RootsResponse>(.get, "\(base)/files/roots")

    static func list(root: String, path: String) -> Endpoint<Listing> {
        Endpoint(.get, "\(base)/files?root_id=\(encode(root))&path=\(encode(path))&sort=modified&order=desc&page_size=200")
    }

    static func downloadPath(root: String, path: String) -> String {
        "\(base)/files/download?root_id=\(encode(root))&path=\(encode(path))"
    }

    /// Nur Admin (sonst 403); die App blendet den Status dann aus.
    static let cookieStatus = Endpoint<CookieStatus>(.get, "\(base)/cookies/status")

    public static func encode(_ value: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+?#")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    /// Ablaufdatum `YYYY-MM-DD` → abgelaufen? (nil = unbekannt)
    public static func isExpired(_ expiresOn: String?, now: Date = Date()) -> Bool? {
        guard let expiresOn else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: expiresOn) else { return nil }
        return date.addingTimeInterval(86_400) < now
    }
}
