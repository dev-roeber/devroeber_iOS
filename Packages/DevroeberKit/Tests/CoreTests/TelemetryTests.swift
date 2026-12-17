import Foundation
import Testing
@testable import Core

@Suite struct TelemetryTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func emptySeriesHasNoData() {
        let series = TelemetrySeries()
        #expect(series.heat(now: now).count == 48)
        #expect(series.heat(now: now).allSatisfy { $0 == nil })
        #expect(series.p95(now: now) == nil)
        #expect(series.measuredSlots(now: now) == 0)
    }

    @Test func samplesLandInTheirSlotAndScaleToPeak() {
        var series = TelemetrySeries()
        series.record(latencyMs: 20, ok: true, at: now)
        series.record(latencyMs: 40, ok: true, at: now.addingTimeInterval(-3600))
        let heat = series.heat(now: now)
        #expect(heat.last == 0.5)
        #expect(heat[45] == 1)
        #expect(series.measuredSlots(now: now) == 2)
    }

    @Test func failureCountsAsPeak() {
        var series = TelemetrySeries()
        series.record(latencyMs: 10, ok: true, at: now.addingTimeInterval(-1800))
        series.record(latencyMs: nil, ok: false, at: now)
        #expect(series.heat(now: now).last == 1)
    }

    @Test func oldSlotsAreDropped() {
        var series = TelemetrySeries()
        series.record(latencyMs: 10, ok: true, at: now.addingTimeInterval(-25 * 3600))
        series.record(latencyMs: 10, ok: true, at: now)
        #expect(series.slots.count == 1)
    }

    @Test func p95PicksUpperValue() {
        var series = TelemetrySeries()
        for value in 1...20 { series.record(latencyMs: Double(value), ok: true, at: now) }
        #expect(series.p95(now: now) == 19)
    }

    @Test @MainActor func storePersistsByToolName() throws {
        let defaults = try #require(UserDefaults(suiteName: "telemetry-test-\(UUID().uuidString)"))
        let store = TelemetryStore(defaults: defaults)
        store.record([ToolHealth(name: "ytdl", ok: true, latencyMs: 12)], at: now)
        let reloaded = TelemetryStore(defaults: defaults)
        #expect(reloaded.series(for: "ytdl").p95(now: now) == 12)
        #expect(reloaded.series(for: "Diktat").measuredSlots(now: now) == 0)
    }
}

@Suite struct TelemetrySummaryTests {
    @Test func separatesMissingStoppedAndFailedChecks() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var s = TelemetrySeries()
        for (i, state) in ["online", "degraded", "offline", "unknown", "stopped"].enumerated() {
            let item = ToolHealth(name: "demo", state: state, httpStatus: 200)
            s.record(latencyMs: Double(i * 10), ok: item.level != .offline, at: now, tool: item)
        }
        s.record(latencyMs: 120, ok: true, at: now.addingTimeInterval(-7200))
        let info = s.summary(now: now, hours: 1)
        #expect(info.samples == 5 && info.measured == 1 && info.fields == 2)
        #expect(info.online == 1 && info.degraded == 1 && info.stopped == 1)
        #expect(info.failures == 1 && info.unknown == 1 && info.historical == 0)
        #expect(info.median == 20 && info.p95 == 40 && info.average == 20)
        #expect(info.lastStatus == 200 && info.lastLatency == 40)
        #expect(s.summary(now: now).samples == 6)
    }

    @Test func oldStoredSlotsRemainReadable() throws {
        let json = #"{"slots":{"100":{"samples":2,"failures":1,"latencies":[4,8]}}}"#
        let series = try JSONDecoder().decode(TelemetrySeries.self, from: Data(json.utf8))
        let result = series.summary(now: Date(timeIntervalSince1970: 180000))
        #expect(result.median == 6 && result.historical == 1 && result.online == 0)
        #expect(series.summary(now: Date(timeIntervalSince1970: 300000)).median == nil)
    }
}
