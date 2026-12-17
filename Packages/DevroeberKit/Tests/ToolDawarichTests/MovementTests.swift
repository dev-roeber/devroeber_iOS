import Foundation
import Testing
@testable import ToolDawarich

@Suite struct MovementTests {
    private func point(_ id: Int, meters: Double) -> DawarichAPI.Point {
        .init(id: id, latitude: meters / 111195, longitude: 0, timestamp: Double(id * 60), accuracy: 9)
    }

    @Test func stationaryScatterDoesNotAccumulateDistance() {
        let track = DawarichTrack((0..<103).map { point($0, meters: $0 % 2 == 0 ? 6 : -6) })
        #expect(track.distanceKm > 1)
        #expect(track.filtered.distanceKm == 0)
        #expect(track.filtered.stops.count == 1)
        #expect(track.points.count == 103)
    }

    @Test func noShortcutsAcrossGaps() {
        let track = DawarichTrack([point(1, meters: 0), point(2, meters: 85),
                                   point(3, meters: 1), point(60, meters: 600)])
        #expect(track.filtered.distanceKm < 0.002)
        #expect(track.filtered.suppressed == 1)
    }

    @Test func walkingRemainsVisible() {
        let movement = Movement((0...10).map { point($0, meters: Double($0 * 60)) })
        #expect(movement.distanceKm > 0.59 && movement.distanceKm < 0.61)
        #expect(movement.stops.isEmpty)
    }

    @Test func periodsAndTimelineWindows() {
        let now = Date(timeIntervalSince1970: 1715000000)
        for period in DawarichAPI.Range.allCases {
            let interval = period.interval(now: now)
            let windows = Journal.windows(interval)
            #expect(windows.first?.end == interval.end)
            #expect(windows.last?.start == interval.start)
            #expect(windows.allSatisfy { $0.duration <= 31 * 86400 })
            #expect(windows.reduce(0) { $0 + $1.duration } == interval.duration)
        }
        #expect(DawarichAPI.Range.live.interval(now: now).duration == 3600)
        #expect(DawarichAPI.Range.year.interval(now: now).duration >= 365 * 86400)
    }

    @Test func overnightStayIsOnePlaceAndSplitAtLocalMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
        let json = #"{"type":"visit","visit_id":5,"name":"Salon (Hairdresser)","status":"suggested","started_at":"2026-03-28T22:00:00+01:00","ended_at":"2026-03-30T01:00:00+02:00"}"#
        let entry = try JSONDecoder().decode(JournalEntry.self, from: Data(json.utf8))
        let interval = try DateInterval(start: #require(entry.start), end: #require(entry.end))
        let journal = Journal([entry, entry], interval: interval, calendar: calendar)
        #expect(journal.days.count == 3)
        #expect(journal.days.first?.rows.first?.seconds == 3600)
        #expect(journal.days[1].rows[0].seconds == 23 * 3600)
        #expect(journal.places.first?.visits == 1)
        #expect(journal.places.first?.id == "Salon (Friseur)")
        #expect(journal.days[1].rows[0].suggested)
    }

    @Test func midnightIsNotCountedTwice() throws {
        let json = #"{"type":"journey","track_id":2,"distance":4,"started_at":"1970-01-01T23:00:00Z","ended_at":"1970-01-02T01:00:00Z"}"#
        let item = try JSONDecoder().decode(JournalEntry.self, from: Data(json.utf8))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let interval = try DateInterval(start: #require(item.start), end: #require(item.end))
        let journal = Journal([item], interval: interval, calendar: calendar)
        let samples = [point(1439, meters: 0), point(1440, meters: 2)]
        #expect(journal.days[0].rows[0].slice(samples).count == 1)
        #expect(journal.days[1].rows[0].slice(samples).count == 1)
        #expect(journal.days[0].rows[0].portionKm == 2)
    }
}

@Suite struct InsightTests {
    func samples(_ meters: [Double]) -> [DawarichAPI.Point] {
        meters.enumerated().map { index, offset in
            .init(id: index, latitude: offset / 111195, longitude: 0, timestamp: Double(index * 30), accuracy: 9)
        }
    }

    @Test func noisyRestAndShortReturnTrip() {
        let rest = [0.0, 3, -5, 6, 1, -3, 5, 42, 59, -2, 4, -7, 26, 28, 12, 0]
        let stationary = Movement(samples(rest))
        #expect(stationary.distanceKm == 0 && stationary.stops.count == 1)
        let trip = Movement(samples(rest + [140, 280, 400, 280, 140] + rest))
        #expect(trip.stops.count == 2)
        #expect(trip.distanceKm > 0.75 && trip.distanceKm < 0.85)
    }

    @Test func accuracyAndGaps() {
        var data = samples([0, 10, 20, 50])
        data[0].accuracy = nil
        data[1].accuracy = -1
        data[3].accuracy = 33
        data[3].timestamp = 3600
        let q = TrackQuality(data)
        #expect(q.gapCount == 1 && q.longestInterval == 3540)
        #expect(q.accuracyMedian == 21 && q.accuracyP95 == 33)
        #expect(q.precise == 1 && q.withAccuracy == 2)
        #expect(q.hourly.reduce(0, +) == 4 && q.medianInterval == 30)
        #expect(TrackQuality([]).medianInterval == nil)
    }

    @Test func requestTiming() async {
        let metrics = FetchMetrics()
        await metrics.record(resource: "timeline", bytes: 42, duration: .milliseconds(50), ok: true)
        await metrics.record(resource: "points", bytes: 8, duration: .milliseconds(10), ok: false)
        let info = await metrics.result
        #expect(info.requests == 2 && info.failed == 1 && info.bytes == 50)
        #expect(info.timelineWindows == 1 && info.pointPages == 1 && info.stats == 0)
        #expect(info.milliseconds == 60 && info.slowest == 50)
    }
}
