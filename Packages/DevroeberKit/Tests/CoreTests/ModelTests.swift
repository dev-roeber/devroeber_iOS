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

    @Test func trafficFromServer() throws {
        // Echte Feldnamen aus dashboard/server.py `_traffic_snapshot` (2026-12-13).
        let json = #"{"tools":[],"traffic":{"source":"forward_auth","window_seconds":300,"requests":62,"allowed":50,"redirected":10,"denied":2,"per_minute":12.4,"apps":{"ytdl-sub":40}}}"#
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let traffic = try #require(try decoder.decode(ToolHealthResponse.self, from: Data(json.utf8)).traffic)
        #expect(traffic.requests == 62)
        #expect(traffic.denied == 2)
        #expect(traffic.apps?["ytdl-sub"] == 40)
        #expect(traffic.rateLabel == "12,4/min · 5 min")
    }

    @Test func trafficMissingOnOlderServer() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let response = try decoder.decode(ToolHealthResponse.self, from: Data(#"{"tools":[]}"#.utf8))
        #expect(response.traffic == nil)
    }

    @Test func stoppedToolIsNotOnline() throws {
        let json = #"{"tools":[{"name":"n8n","ok":true,"state":"stopped","controllable":true}]}"#
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let tool = try decoder.decode(ToolHealthResponse.self, from: Data(json.utf8)).tools[0]
        #expect(tool.isStopped)
        #expect(tool.level == .unknown)
        #expect(tool.controllable == true)
    }

    @Test func controlEndpointBody() throws {
        let endpoint = try HubAPI.control(tool: "Windows-VM", action: .restart)
        #expect(endpoint.path == "/api/tools/control")
        #expect(endpoint.method == .post)
        let body = try JSONSerialization.jsonObject(with: endpoint.body ?? Data()) as? [String: String]
        #expect(body == ["tool": "Windows-VM", "action": "restart"])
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

@Suite struct ServerEnvironmentTests {
    @Test func keepsQueryString() {
        let url = ServerEnvironment.production.url(for: "/filesharing/api/send/upload/abc/chunk?index=3")
        #expect(url.absoluteString == "https://devroeber.de/filesharing/api/send/upload/abc/chunk?index=3")
    }

    @Test func plainPathHasNoQuery() {
        let url = ServerEnvironment.production.url(for: "api/tools")
        #expect(url.absoluteString == "https://devroeber.de/api/tools")
    }
}
