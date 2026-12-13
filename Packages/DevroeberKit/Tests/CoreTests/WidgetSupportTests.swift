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

    @Test func emptySnapshotHasNoData() {
        #expect(StatusSnapshot(health: []).headline == "keine Daten")
    }
}
