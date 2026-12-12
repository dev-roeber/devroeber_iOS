import Foundation

/// Basis-URL des Hubs. Austauschbar, damit später z. B. ein Test-Server möglich ist.
public struct ServerEnvironment: Sendable, Hashable, Codable {
    public var baseURL: URL

    public init(baseURL: URL) {
        self.baseURL = baseURL
    }

    public static let production = ServerEnvironment(baseURL: URL(string: "https://devroeber.de")!)

    public var host: String { baseURL.host ?? baseURL.absoluteString }

    /// Baut eine absolute URL zu einem Pfad wie `/api/tools` oder `/x/api/chunk?index=2`.
    /// Der Query-Teil muss bereits URL-kodiert sein.
    public func url(for path: String) -> URL {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) ?? URLComponents()
        let parts = path.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let pathPart = String(parts[0])
        components.path = pathPart.hasPrefix("/") ? pathPart : "/" + pathPart
        components.percentEncodedQuery = parts.count > 1 ? String(parts[1]) : nil
        return components.url ?? baseURL
    }
}
