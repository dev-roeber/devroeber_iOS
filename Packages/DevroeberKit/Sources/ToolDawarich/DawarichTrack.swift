import Foundation

struct DawarichTrack: Sendable {
    typealias Point = DawarichAPI.Point
    private(set) var points: [Point] = []
    private(set) var lines: [[Point]] = []
    private(set) var distanceKm = 0.0
    let quality: TrackQuality
    private(set) var filtered = Movement()
    private(set) var rejected = 0

    enum PageError: LocalizedError {
        case incomplete
        var errorDescription: String? { "Unvollständige Standortdaten. Bitte erneut laden." }
    }

    static func load(page fetch: (Int) async throws -> ([Point], Int?)) async throws -> Self {
        var ids = Set<Int>()
        var raw = [Point]()
        var page = 1
        var expected: Int?
        while true {
            try Task.checkCancellation()
            let (batch, pages) = try await fetch(page)
            if let pages {
                guard expected == nil || expected == pages,
                      pages >= page || (pages == 0 && page == 1 && batch.isEmpty)
                else { throw PageError.incomplete }
                expected = pages
            }
            if batch.isEmpty {
                guard expected == nil || (page == 1 && (expected ?? 0) <= 1)
                else { throw PageError.incomplete }
                break
            }
            let previous = raw.count
            for point in batch where ids.insert(point.id).inserted { raw.append(point) }
            guard raw.count > previous else { throw PageError.incomplete }
            if let expected {
                if page == expected { break }
            } else if batch.count < DawarichAPI.pageSize { break }
            page += 1
        }
        try Task.checkCancellation()
        return Self(raw)
    }

    init(_ raw: [Point] = []) {
        points = raw.filter {
            (-90...90).contains($0.latitude) && (-180...180).contains($0.longitude)
                && $0.timestamp.isFinite
        }.sorted { ($0.timestamp, $0.id) < ($1.timestamp, $1.id) }
        rejected = raw.count - points.count
        quality = TrackQuality(points)
        filtered = Movement(points)
        // Nur die Zeichnung ausdünnen. Jede Messung zählt für die GPS-Strecke.
        let step = max(1, (points.count + 4999) / 5000)
        var segment = [Point]()
        for (index, point) in points.enumerated() {
            if index > 0 {
                let previous = points[index - 1]
                let seconds = point.timestamp - previous.timestamp
                let km = DawarichAPI.haversineKm(previous, point)
                // Keine Luftlinien über lange Pausen oder Sprünge über 1200 km/h.
                if seconds > 1800 || km * 3 > seconds {
                    if segment.last != previous { segment.append(previous) }
                    if segment.count > 1 { lines.append(segment) }
                    segment = []
                } else {
                    distanceKm += km
                }
            }
            if segment.isEmpty || index.isMultiple(of: step) || index == points.count - 1 {
                segment.append(point)
            }
        }
        if segment.count > 1 { lines.append(segment) }
    }
}

struct JournalResponse: Decodable, Sendable {
    let days: [JournalDay]
}

struct JournalDay: Decodable, Sendable {
    let date: String
    let entries: [JournalEntry]
}

struct JournalEntry: Decodable, Sendable {
    let type: String
    let name: String?
    let status: String?
    let started_at: String
    let ended_at: String
    let visit_id: Int?
    let track_id: Int?
    let distance: Double?

    var start: Date? { Self.parse(started_at) }
    var end: Date? { Self.parse(ended_at) }

    private static func parse(_ text: String) -> Date? {
        (try? Date(text, strategy: .iso8601)) ??
        (try? Date(text, strategy: .iso8601.time(includingFractionalSeconds: true)))
    }

    func points(in track: DawarichTrack) -> [DawarichAPI.Point] {
        guard let start, let end else { return [] }
        return track.points.filter { $0.date >= start && $0.date <= end }
    }
}
