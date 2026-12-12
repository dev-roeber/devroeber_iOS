import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Abstraktion über URLSession, damit der API-Client ohne Netz testbar ist.
public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

/// Standard-Transport. Nutzt den geteilten Cookie-Speicher, damit die Session-Cookie
/// (`ytdl_session`) auch in die Web-Module übernommen werden kann.
public struct URLSessionTransport: HTTPTransport, @unchecked Sendable {
    private let session: URLSession

    public init(session: URLSession = URLSessionTransport.makeDefaultSession()) {
        self.session = session
    }

    public static func makeDefaultSession() -> URLSession {
        let configuration = URLSessionConfiguration.default
        configuration.httpCookieStorage = .shared
        configuration.httpCookieAcceptPolicy = .always
        configuration.httpShouldSetCookies = true
        configuration.timeoutIntervalForRequest = 20
        return URLSession(configuration: configuration)
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.transport("Keine HTTP-Antwort")
        }
        return (data, http)
    }
}
