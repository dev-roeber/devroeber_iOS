import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import Core

/// Skriptbarer Transport: Handler bekommt den Request und liefert Status + JSON.
final class MockTransport: HTTPTransport, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest, Int) -> (Int, String)

    private let lock = NSLock()
    private var _requests: [URLRequest] = []
    private let handler: Handler
    private let delayNanoseconds: UInt64

    init(delayNanoseconds: UInt64 = 0, handler: @escaping Handler) {
        self.handler = handler
        self.delayNanoseconds = delayNanoseconds
    }

    var requests: [URLRequest] { lock.withLock { _requests } }
    var paths: [String] { requests.compactMap { $0.url?.path } }
    func count(path: String) -> Int { paths.filter { $0 == path }.count }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let index: Int = lock.withLock {
            _requests.append(request)
            return _requests.count - 1
        }
        if delayNanoseconds > 0 { try await Task.sleep(nanoseconds: delayNanoseconds) }
        let (status, body) = handler(request, index)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
        return (Data(body.utf8), response)
    }
}

/// Simuliert den Hub: Sitzung gültig, bis `expire()` gerufen wird.
final class FakeHub: @unchecked Sendable {
    private let lock = NSLock()
    private var loggedIn = false
    var password = "geheim"
    var loginStatusOverride: Int?

    func expire() { lock.withLock { loggedIn = false } }

    lazy var transport = MockTransport(delayNanoseconds: 5_000_000) { [unowned self] request, _ in
        self.handle(request)
    }

    private func handle(_ request: URLRequest) -> (Int, String) {
        lock.withLock {
            switch request.url?.path {
            case "/api/auth/login":
                if let loginStatusOverride { return (loginStatusOverride, #"{"detail":"Zu viele Fehlversuche"}"#) }
                let body = request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: String] } ?? [:]
                guard body["password"] == password else { return (401, #"{"detail":"Ungültige Zugangsdaten"}"#) }
                loggedIn = true
                return (200, #"{"ok":true,"username":"\#(body["username"] ?? "")","role":"admin"}"#)
            case "/api/auth/me":
                return loggedIn ? (200, #"{"ok":true,"username":"sebastian","role":"admin"}"#) : (401, #"{"detail":"Nicht angemeldet"}"#)
            case "/api/tools":
                return loggedIn ? (200, #"{"ok":true,"tools":[{"name":"ytdl","icon":"⬇","url":"https://devroeber.de/ytdl/","scope":"public"}]}"#)
                                : (401, #"{"detail":"Nicht angemeldet"}"#)
            default:
                return (404, #"{"detail":"Not Found"}"#)
            }
        }
    }
}
