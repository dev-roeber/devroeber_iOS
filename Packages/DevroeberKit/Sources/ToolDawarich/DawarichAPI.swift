import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Dawarich-API (eigene Instanz unter `https://dawarich.devroeber.de`, Version 1.19.0 laut
/// Antwort-Header `x-dawarich-version`). Caddy reicht die Domain ohne forward_auth an Dawarich durch;
/// die API verlangt den persönlichen API-Key (`Authorization: Bearer …`), nicht die Hub-Sitzung.
/// Die App liest nur (Punkte, Statistik), sie sendet keine Standorte.
public enum DawarichAPI {
    /// Ein Standortpunkt aus `GET /api/v1/points`. Ältere Dawarich-Versionen liefern Koordinaten als Text,
    /// daher wird tolerant gelesen.
    public struct Point: Decodable, Sendable, Hashable, Identifiable {
        public var id: Int
        public var latitude: Double
        public var longitude: Double
        /// Unix-Sekunden.
        public var timestamp: Double
        public var velocity: Double?
        public var accuracy: Double?
        public var battery: Double?
        public var city: String?
        public var country: String?

        public init(id: Int, latitude: Double, longitude: Double, timestamp: Double, velocity: Double? = nil,
                    accuracy: Double? = nil, battery: Double? = nil, city: String? = nil, country: String? = nil) {
            self.id = id
            self.latitude = latitude
            self.longitude = longitude
            self.timestamp = timestamp
            self.velocity = velocity
            self.accuracy = accuracy
            self.battery = battery
            self.city = city
            self.country = country
        }

        enum CodingKeys: String, CodingKey {
            case id, latitude, longitude, timestamp, velocity, accuracy, battery, city, country
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(Int.self, forKey: .id)
            latitude = try Self.number(c, .latitude) ?? { throw DecodingError.dataCorruptedError(forKey: .latitude, in: c, debugDescription: "keine Breite") }()
            longitude = try Self.number(c, .longitude) ?? { throw DecodingError.dataCorruptedError(forKey: .longitude, in: c, debugDescription: "keine Länge") }()
            timestamp = try Self.number(c, .timestamp) ?? 0
            velocity = try Self.number(c, .velocity)
            accuracy = try Self.number(c, .accuracy)
            battery = try Self.number(c, .battery)
            city = try? c.decodeIfPresent(String.self, forKey: .city)
            country = try? c.decodeIfPresent(String.self, forKey: .country)
        }

        static func number(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) throws -> Double? {
            if let value = try? c.decodeIfPresent(Double.self, forKey: key) { return value }
            if let text = try? c.decodeIfPresent(String.self, forKey: key) { return Double(text) }
            return nil
        }

        public var date: Date { Date(timeIntervalSince1970: timestamp) }
    }

    /// `GET /api/v1/stats`. Dawarich liefert hier camelCase-Schlüssel.
    public struct Stats: Decodable, Sendable, Hashable {
        public struct Year: Decodable, Sendable, Hashable, Identifiable {
            public var year: Int
            public var totalDistanceKm: Double
            public var totalCountriesVisited: Double
            public var totalCitiesVisited: Double
            public var monthlyDistanceKm: [String: Double]
            public var id: Int { year }

            public static let monthKeys = ["january", "february", "march", "april", "may", "june", "july",
                                           "august", "september", "october", "november", "december"]

            /// Kilometer je Monat, Januar zuerst; fehlende Monate = 0.
            public var months: [Double] { Self.monthKeys.map { monthlyDistanceKm[$0] ?? 0 } }
        }

        public var totalDistanceKm: Double
        public var totalPointsTracked: Double
        public var totalReverseGeocodedPoints: Double?
        public var totalCountriesVisited: Double
        public var totalCitiesVisited: Double
        public var yearlyStats: [Year]
    }

    /// Zeitraum der Spur.
    public enum Range: String, CaseIterable, Identifiable, Sendable {
        case today = "Heute", week = "7 Tage", month = "30 Tage"
        public var id: String { rawValue }

        public func interval(now: Date = Date(), calendar: Calendar = .current) -> DateInterval {
            switch self {
            case .today: return DateInterval(start: calendar.startOfDay(for: now), end: now)
            case .week: return DateInterval(start: now.addingTimeInterval(-7 * 86_400), end: now)
            case .month: return DateInterval(start: now.addingTimeInterval(-30 * 86_400), end: now)
            }
        }
    }

    /// Höchstens so viele Punkte je Seite (Dawarich erlaubt bis 10 000).
    public static let pageSize = 2_000
    /// Höchstens so viele Seiten je Abruf, damit 30 Tage auf dem iPhone flüssig bleiben.
    public static let maxPages = 5

    /// API-Basis aus der Tool-URL (`https://dawarich.devroeber.de/` → `…/api/v1`).
    public static func base(from toolURL: URL) -> URL {
        var components = URLComponents()
        components.scheme = toolURL.scheme ?? "https"
        components.host = toolURL.host
        components.port = toolURL.port
        components.path = "/api/v1"
        return components.url ?? toolURL
    }

    public static func pointsURL(base: URL, interval: DateInterval, page: Int) -> URL {
        var components = URLComponents(url: base.appendingPathComponent("points"), resolvingAgainstBaseURL: false)!
        let format = ISO8601DateFormatter()
        format.formatOptions = [.withInternetDateTime]
        components.queryItems = [
            URLQueryItem(name: "start_at", value: format.string(from: interval.start)),
            URLQueryItem(name: "end_at", value: format.string(from: interval.end)),
            URLQueryItem(name: "order", value: "asc"),
            URLQueryItem(name: "per_page", value: String(pageSize)),
            URLQueryItem(name: "page", value: String(page)),
        ]
        return components.url!
    }

    public static func statsURL(base: URL) -> URL { base.appendingPathComponent("stats") }

    /// Anfrage mit API-Key im Kopf (nicht in der URL, damit er nicht in Logs landet).
    public static func request(_ url: URL, apiKey: String) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    /// Strecke einer Spur in Kilometern (Großkreis, Punkte in zeitlicher Reihenfolge).
    public static func distanceKm(_ points: [Point]) -> Double {
        guard points.count > 1 else { return 0 }
        var total = 0.0
        for index in 1..<points.count {
            total += haversineKm(points[index - 1], points[index])
        }
        return total
    }

    static func haversineKm(_ a: Point, _ b: Point) -> Double {
        let radius = 6_371.0
        let dLat = (b.latitude - a.latitude) * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let lat1 = a.latitude * .pi / 180
        let lat2 = b.latitude * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * radius * asin(min(1, sqrt(h)))
    }
}

/// Lesender Dawarich-Zugang mit dem API-Key.
public struct DawarichClient: Sendable {
    public enum Failure: Error, Equatable, LocalizedError {
        case unauthorized
        case http(Int)
        case unreachable(String)

        public var errorDescription: String? {
            switch self {
            case .unauthorized: return "Dawarich lehnt den API-Key ab (401)."
            case .http(let code): return "Dawarich antwortet mit HTTP \(code)."
            case .unreachable(let text): return "Dawarich nicht erreichbar: \(text)"
            }
        }
    }

    let base: URL
    let apiKey: String
    let session: URLSession

    public init(toolURL: URL, apiKey: String) {
        self.base = DawarichAPI.base(from: toolURL)
        self.apiKey = apiKey
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        self.session = URLSession(configuration: configuration)
    }

    func get<T: Decodable>(_ url: URL, as type: T.Type) async throws -> (T, HTTPURLResponse) {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: DawarichAPI.request(url, apiKey: apiKey))
        } catch {
            throw Failure.unreachable(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw Failure.unreachable("keine HTTP-Antwort") }
        if http.statusCode == 401 { throw Failure.unauthorized }
        guard (200..<300).contains(http.statusCode) else { throw Failure.http(http.statusCode) }
        return (try JSONDecoder().decode(T.self, from: data), http)
    }

    public func stats() async throws -> DawarichAPI.Stats {
        try await get(DawarichAPI.statsURL(base: base), as: DawarichAPI.Stats.self).0
    }

    /// Alle Punkte des Zeitraums, seitenweise bis `maxPages`. `truncated` = es gäbe noch mehr.
    public func points(in interval: DateInterval) async throws -> (points: [DawarichAPI.Point], truncated: Bool) {
        var all: [DawarichAPI.Point] = []
        var page = 1
        while page <= DawarichAPI.maxPages {
            let (batch, response) = try await get(DawarichAPI.pointsURL(base: base, interval: interval, page: page),
                                                  as: [DawarichAPI.Point].self)
            all += batch
            let totalPages = Int(response.value(forHTTPHeaderField: "X-Total-Pages") ?? "") ?? page
            if page >= totalPages || batch.isEmpty { return (all, false) }
            page += 1
        }
        return (all, true)
    }
}
