import Foundation
import Testing
@testable import ToolDawarich

@Suite struct DawarichAPITests {
    @Test func pointDecodesNumbersAndStrings() throws {
        // Felder wie Dawarich 1.19.0 `GET /api/v1/points`; ältere Versionen liefern Koordinaten als Text.
        let json = #"[{"id":1,"latitude":52.52,"longitude":13.405,"timestamp":1765600000,"velocity":"4.2","accuracy":8,"battery":77,"city":"Berlin","country":"Germany"},{"id":2,"latitude":"52.53","longitude":"13.41","timestamp":1765600060}]"#
        let points = try JSONDecoder().decode([DawarichAPI.Point].self, from: Data(json.utf8))
        #expect(points.count == 2)
        #expect(points[0].velocity == 4.2)
        #expect(points[1].latitude == 52.53)
        #expect(points[0].city == "Berlin")
    }

    @Test func statsDecodeCamelCase() throws {
        let json = #"{"totalDistanceKm":1234.5,"totalPointsTracked":99000,"totalReverseGeocodedPoints":5,"totalCountriesVisited":4,"totalCitiesVisited":31,"yearlyStats":[{"year":2026,"totalDistanceKm":800,"totalCountriesVisited":2,"totalCitiesVisited":10,"monthlyDistanceKm":{"january":10,"december":55.5}}]}"#
        let stats = try JSONDecoder().decode(DawarichAPI.Stats.self, from: Data(json.utf8))
        #expect(stats.totalCitiesVisited == 31)
        let months = stats.yearlyStats[0].months
        #expect(months.count == 12)
        #expect(months[0] == 10 && months[11] == 55.5 && months[5] == 0)
    }

    @Test func urlsAndBearerHeader() throws {
        let base = DawarichAPI.base(from: URL(string: "https://dawarich.devroeber.de/")!)
        #expect(base.absoluteString == "https://dawarich.devroeber.de/api/v1")
        let interval = DateInterval(start: Date(timeIntervalSince1970: 0), end: Date(timeIntervalSince1970: 3600))
        let url = DawarichAPI.pointsURL(base: base, interval: interval, page: 2)
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(url.path == "/api/v1/points")
        #expect(items.contains(URLQueryItem(name: "start_at", value: "1970-01-01T00:00:00Z")))
        #expect(items.contains(URLQueryItem(name: "page", value: "2")))
        #expect(!url.absoluteString.contains("api_key"))
        let request = DawarichAPI.request(url, apiKey: "k")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer k")
    }

    @Test func distanceBerlinPotsdam() {
        let a = DawarichAPI.Point(id: 1, latitude: 52.5200, longitude: 13.4050, timestamp: 0)
        let b = DawarichAPI.Point(id: 2, latitude: 52.3906, longitude: 13.0645, timestamp: 1)
        let km = DawarichAPI.distanceKm([a, b])
        #expect(km > 26 && km < 28)
        #expect(DawarichAPI.distanceKm([a]) == 0)
    }

    @Test func todayStartsAtMidnight() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let now = Date(timeIntervalSince1970: 1_765_650_000)
        let interval = DawarichAPI.Range.today.interval(now: now, calendar: calendar)
        #expect(calendar.component(.hour, from: interval.start) == 0)
        #expect(interval.end == now)
    }

    @MainActor @Test func modelWithoutKeyDoesNotLoad() async {
        let model = DawarichModel(toolURL: URL(string: "https://dawarich.devroeber.de/")!, store: InMemoryDawarichKeyStore())
        #expect(!model.hasKey)
        await model.reload()
        #expect(!model.loadedOnce)
    }
}
