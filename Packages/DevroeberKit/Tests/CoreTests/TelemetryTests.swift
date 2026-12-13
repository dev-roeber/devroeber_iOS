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
