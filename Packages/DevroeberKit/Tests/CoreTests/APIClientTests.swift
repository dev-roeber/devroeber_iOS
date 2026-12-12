import Foundation
import Testing
@testable import Core

@Suite struct APIClientTests {
    @Test func loginStoresCredentialsAndUser() async throws {
        let hub = FakeHub()
        let store = InMemoryCredentialStore()
        let client = APIClient(transport: hub.transport, credentials: store)

        let user = try await client.login(username: "sebastian", password: "geheim")

        #expect(user == UserSession(username: "sebastian", role: .admin))
        #expect(try store.load() == Credentials(username: "sebastian", password: "geheim"))
        let request = try #require(hub.transport.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
    }

    @Test func wrongPasswordIsReported() async throws {
        let hub = FakeHub()
        let store = InMemoryCredentialStore()
        let client = APIClient(transport: hub.transport, credentials: store)

        await #expect(throws: APIError.invalidCredentials) {
            try await client.login(username: "sebastian", password: "falsch")
        }
        #expect(try store.load() == nil)
    }

    @Test func expiredSessionReloginsSilentlyAndRetries() async throws {
        let hub = FakeHub()
        let store = InMemoryCredentialStore(Credentials(username: "sebastian", password: "geheim"))
        let client = APIClient(transport: hub.transport, credentials: store)

        let tools = try await client.send(HubAPI.tools)

        #expect(tools.tools.map(\.name) == ["ytdl"])
        #expect(hub.transport.paths == ["/api/tools", "/api/auth/login", "/api/tools"])
    }

    @Test func parallelExpiredRequestsShareOneLogin() async throws {
        let hub = FakeHub()
        let store = InMemoryCredentialStore(Credentials(username: "sebastian", password: "geheim"))
        let client = APIClient(transport: hub.transport, credentials: store)

        async let a = client.send(HubAPI.tools)
        async let b = client.send(HubAPI.tools)
        async let c = client.send(HubAPI.me)
        _ = try await (a, b, c)

        #expect(hub.transport.count(path: "/api/auth/login") == 1)
    }

    @Test func changedPasswordDropsStoredCredentials() async throws {
        let hub = FakeHub()
        hub.password = "neu"
        let store = InMemoryCredentialStore(Credentials(username: "sebastian", password: "geheim"))
        let client = APIClient(transport: hub.transport, credentials: store)

        await #expect(throws: APIError.notLoggedIn) {
            try await client.send(HubAPI.tools)
        }
        #expect(try store.load() == nil)
        // Kein zweiter Login-Versuch mit veralteten Daten.
        await #expect(throws: APIError.notLoggedIn) {
            try await client.send(HubAPI.tools)
        }
        #expect(hub.transport.count(path: "/api/auth/login") == 1)
    }

    @Test func serverRateLimitPausesFurtherLogins() async throws {
        let hub = FakeHub()
        hub.loginStatusOverride = 429
        let client = APIClient(transport: hub.transport, credentials: InMemoryCredentialStore())

        await #expect(throws: APIError.rateLimited("Zu viele Fehlversuche")) {
            try await client.login(username: "sebastian", password: "geheim")
        }
        await #expect {
            try await client.login(username: "sebastian", password: "geheim")
        } throws: { error in
            if case APIError.loginThrottled = error { return true }
            return false
        }
        #expect(hub.transport.count(path: "/api/auth/login") == 1)
    }
}

@Suite struct LoginThrottleTests {
    @Test func allowsThreePerMinute() async throws {
        let clock = TestClock()
        let throttle = LoginThrottle(now: { clock.now })
        try await throttle.acquire()
        try await throttle.acquire()
        try await throttle.acquire()
        await #expect(throws: (any Error).self) { try await throttle.acquire() }
        clock.advance(61)
        try await throttle.acquire()
    }
}

final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current = Date(timeIntervalSince1970: 1_000_000)
    var now: Date { lock.withLock { current } }
    func advance(_ seconds: TimeInterval) { lock.withLock { current += seconds } }
}
