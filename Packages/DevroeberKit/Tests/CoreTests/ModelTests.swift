import Foundation
import Testing
@testable import Core

@Suite struct ModelTests {
    @Test func healthLevelFromState() throws {
        let json = #"{"ok":false,"tools":[{"name":"ytdl","label":"ytdl","ok":true,"state":"online","http_status":200,"latency_ms":42},{"name":"n8n","ok":false,"state":"offline","detail":"timeout","latency_ms":3001}]}"#
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let response = try decoder.decode(ToolHealthResponse.self, from: Data(json.utf8))
        #expect(response.tools.map(\.level) == [.online, .offline])
        #expect(response.tools[0].latencyMs == 42)
        #expect(response.tools[0].httpStatus == 200)
    }

    @Test func unknownRoleFallsBackToUser() throws {
        let user = try JSONDecoder().decode(UserSession.self, from: Data(#"{"username":"x","role":"gast"}"#.utf8))
        #expect(user.role == .user)
    }

    @Test func environmentBuildsURLs() {
        #expect(ServerEnvironment.production.url(for: "/api/tools").absoluteString == "https://devroeber.de/api/tools")
        #expect(ServerEnvironment.production.url(for: "api/auth/me").absoluteString == "https://devroeber.de/api/auth/me")
    }
}
