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
