import Foundation

struct Journal: Sendable {
    struct Row: Identifiable, Sendable {
        let id: String
        let title: String
        let visit: Bool
        let suggested: Bool
        let start: Date
        let end: Date
        let fullStart: Date
        let fullEnd: Date
        let km: Double?
        let endsAtMidnight: Bool
        var partial: Bool { start != fullStart || end != fullEnd }
        var seconds: TimeInterval { end.timeIntervalSince(start) }
        var portionKm: Double? {
            guard let km else { return nil }
            return partial ? km * seconds / max(1, fullEnd.timeIntervalSince(fullStart)) : km
        }
        func slice(_ points: [DawarichAPI.Point]) -> ArraySlice<DawarichAPI.Point> {
            func bound(_ date: Date, inclusive: Bool) -> Int {
                var low = 0, high = points.count
                while low < high {
                    let mid = (low + high) / 2
                    if points[mid].date < date || (inclusive && points[mid].date == date) {
                        low = mid + 1
                    } else { high = mid }
                }
                return low
            }
            return points[bound(start, inclusive: false)..<bound(end, inclusive: !endsAtMidnight)]
        }
    }

    struct Day: Identifiable, Sendable {
        let id: Date
        let rows: [Row]
    }

    struct Place: Identifiable, Sendable {
        let id: String
        let visits: Int
        let last: Date
    }

    let days: [Day]
    let places: [Place]

    static func windows(_ interval: DateInterval) -> [DateInterval] {
        var result = [DateInterval]()
        var end = interval.end
        repeat {
            let start = max(interval.start, end.addingTimeInterval(-30 * 86400))
            result.append(DateInterval(start: start, end: end))
            end = start
        } while end > interval.start
        return result
    }

    static func localized(_ name: String?) -> String {
        guard var name, !name.isEmpty else { return "Aufenthalt" }
        for (en, de) in ["Hairdresser":"Friseur", "House":"Wohnhaus", "Fast food":"Schnellrestaurant",
                         "Supermarket":"Supermarkt", "Parking":"Parkplatz", "Fuel":"Tankstelle",
                         "Residential":"Wohngebiet", "Bakery":"Bäckerei", "Pharmacy":"Apotheke"] {
            name = name.replacingOccurrences(of: "(" + en + ")", with: "(" + de + ")", options: .caseInsensitive)
        }
        return name
    }

    init(_ entries: [JournalEntry], interval: DateInterval, calendar: Calendar = .current) {
        var grouped = [Date: [Row]]()
        var visits = [String: [Date]]()
        var seen = Set<String>()
        for item in entries {
            guard item.status != "declined", let a = item.start, let b = item.end, b > a else { continue }
            let visit = item.type == "visit"
            let key = item.type + ":" + ((item.visit_id ?? item.track_id).map(String.init)
                ?? (item.started_at + item.ended_at + (item.name ?? "")))
            guard seen.insert(key).inserted else { continue }
            let title = visit ? Self.localized(item.name) : "Unterwegs"
            var cursor = max(a, interval.start)
            let limit = min(b, interval.end)
            guard cursor < limit else { continue }
            if visit { visits[title, default: []].append(limit) }
            while cursor < limit {
                guard let day = calendar.dateInterval(of: .day, for: cursor), day.end > cursor else { break }
                let end = min(limit, day.end)
                let midnight = end == day.end || (end == interval.end && day.end.timeIntervalSince(end) == 1)
                let row = Row(id: key, title: title, visit: visit, suggested: item.status == "suggested",
                              start: cursor, end: end, fullStart: a, fullEnd: b, km: item.distance,
                              endsAtMidnight: midnight)
                grouped[day.start, default: []].append(row)
                cursor = end
            }
        }
        days = grouped.map { Day(id: $0.key, rows: $0.value.sorted { $0.start < $1.start }) }
            .sorted { $0.id > $1.id }
        places = visits.map { Place(id: $0.key, visits: $0.value.count, last: $0.value.max()!) }
            .sorted { $0.last > $1.last }
    }
}
