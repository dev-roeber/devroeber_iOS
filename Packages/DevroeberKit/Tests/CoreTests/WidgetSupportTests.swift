import Foundation
import Testing
@testable import Core

@Suite struct WidgetSupportTests {
    @Test func snapshotCountsAndIgnoresStopped() {
        let snapshot = StatusSnapshot(health: [
            ToolHealth(name: "ytdl", ok: true),
            ToolHealth(name: "Diktat", ok: false),
            ToolHealth(name: "Firefox", ok: true, state: "stopped"),
        ])
        #expect(snapshot.total == 2)
        #expect(snapshot.online == 1)
        #expect(snapshot.problems == ["Diktat"])
        #expect(snapshot.headline == "1 gestört")
        #expect(snapshot.tools.count == 3)
        #expect(snapshot.tools[2].stopped)
        #expect(snapshot.tools[1].level == .offline)
    }

    @Test func snapshotCarriesTraffic() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let withTraffic = try decoder.decode(ToolHealthResponse.self, from: Data(#"{"tools":[],"traffic":{"window_seconds":300,"requests":5,"allowed":5,"redirected":0,"denied":0,"per_minute":1}}"#.utf8))
        #expect(StatusSnapshot(response: withTraffic).trafficShort == "1/min")
        let without = try decoder.decode(ToolHealthResponse.self, from: Data(#"{"tools":[]}"#.utf8))
        #expect(StatusSnapshot(response: without).trafficShort == nil)
    }

    @Test func emptySnapshotHasNoData() {
        #expect(StatusSnapshot(health: []).headline == "keine Daten")
    }
}
