import Foundation
import Testing
@testable import ToolDawarich

@Suite struct DawarichTrackTests {
    private func point(_ id: Int) -> DawarichAPI.Point {
        .init(id: id, latitude: 52, longitude: 10 + Double(id) / 100000, timestamp: Double(id))
    }

    @Test func loadsBeyondFivePages() async throws {
        let track = try await DawarichTrack.load { page in
            let start = (page - 1) * 2000
            return ((start..<min(start + 2000, 10001)).map(point), 6)
        }
        #expect(track.points.count == 10001)
        #expect(track.points.last?.id == 10000)
        #expect(track.lines.first?.last?.id == 10000)
        #expect(track.lines[0].count < 5000)
        #expect(track.distanceKm > 6.8 && track.distanceKm < 6.9)
    }

    @Test func rejectsMissingPages() async {
        await #expect(throws: DawarichTrack.PageError.self) {
            _ = try await DawarichTrack.load { page in (page == 1 ? [point(1)] : [], 2) }
        }
    }

    @Test func emptyTrack() async throws {
        let track = try await DawarichTrack.load { _ in ([], 0) }
        #expect(track.points.isEmpty)
    }

    @Test func splitsGapsAndSorts() {
        var bad = point(3002)
        bad.latitude = 91
        let track = DawarichTrack([bad, point(3001), point(3000), point(1), point(2)])
        #expect(track.lines.count == 2)
        #expect(track.points.last?.id == 3001)
        #expect(track.distanceKm < 0.002)
        #expect(track.rejected == 1)
    }

    @Test func summerTime() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
        let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 29)))
        let interval = DawarichAPI.dayInterval(date, now: date.addingTimeInterval(100000), calendar: calendar)
        #expect(interval.duration == 23 * 3600 - 1)
    }

    @Test func journalSelection() throws {
        let json = #"{"days":[{"date":"1970-01-01","entries":[{"type":"visit","name":"Park","started_at":"1970-01-01T01:00:01+01:00","ended_at":"1970-01-01T00:00:02Z"},{"type":"journey","distance":1.5,"started_at":"1970-01-01T00:00:03Z","ended_at":"1970-01-01T00:00:06Z"}]}]}"#
        let day = try JSONDecoder().decode(JournalResponse.self, from: Data(json.utf8)).days[0]
        #expect(day.entries[0].points(in: DawarichTrack((0...4).map(point))).map(\.id) == [1, 2])
        #expect(day.entries[1].distance == 1.5)
    }
}
