import Foundation

/// Basis-URL des Hubs. Austauschbar, damit später z. B. ein Test-Server möglich ist.
public struct ServerEnvironment: Sendable, Hashable, Codable {
    public var baseURL: URL

    public init(baseURL: URL) {
        self.baseURL = baseURL
    }

    public static let production = ServerEnvironment(baseURL: URL(string: "https://devroeber.de")!)

    public var host: String { baseURL.host ?? baseURL.absoluteString }

    /// Baut eine absolute URL zu einem Pfad wie `/api/tools`.
    public func url(for path: String) -> URL {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) ?? URLComponents()
        components.path = path.hasPrefix("/") ? path : "/" + path
        return components.url ?? baseURL
    }
}
