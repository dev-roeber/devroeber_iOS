import Foundation

/// Local display estimate only. A compact group must persist before it becomes a stop.
struct Movement: Sendable {
    typealias Point = DawarichAPI.Point
    struct Stop: Sendable {
        let center: Point
        let radius: Double
        let duration: TimeInterval
    }

    private(set) var stops: [Stop] = []
    private(set) var lines: [[Point]] = []
    private(set) var distanceKm = 0.0
    private(set) var suppressed = 0

    init(_ points: [Point] = []) {
        let stride = max(1, (points.count + 4999) / 5000)
        var segment = [Point]()
        var previous: Point?
        var index = 0
        func meters(_ a: Point, _ b: Point) -> Double { DawarichAPI.haversineKm(a, b) * 1000 }
        func flush() {
            if let previous, segment.last != previous { segment.append(previous) }
            if segment.count > 1 { lines.append(segment) }
            segment = []
        }
        func accept(_ p: Point, until end: Double) {
            if let last = previous {
                let elapsed = p.timestamp - last.timestamp
                let km = DawarichAPI.haversineKm(last, p)
                if elapsed > 1800 || km * 3 > elapsed {
                    flush()
                } else {
                    distanceKm += km
                }
            }
            if segment.isEmpty || index.isMultiple(of: stride) { segment.append(p) }
            previous = p
            previous?.timestamp = end
        }
        while index < points.count {
            let p = points[index]
            var radius = min(50, max(18, (p.accuracy ?? 10) * 3))
            // Discard isolated excursions returning immediately to the same small area.
            if let last = previous, index + 1 < points.count {
                let next = points[index + 1]
                if next.timestamp - last.timestamp <= 120, meters(last, next) < 15,
                   (index < 2 || meters(points[index - 2], last) < 35),
                   meters(last, p) > max(60, radius * 2) {
                    suppressed += 1
                    index += 1
                    continue
                }
            }
            var upper = index + 1
            while upper < points.count,
                  points[upper].timestamp - points[upper - 1].timestamp <= 1800,
                  meters(p, points[upper]) <= radius {
                upper += 1
            }
            let last = points[upper - 1]
            let duration = last.timestamp - p.timestamp
            if upper - index >= 3 && duration >= 180 {
                var center = p
                let sample = points[index..<upper]
                center.latitude = sample.reduce(0) { $0 + $1.latitude } / Double(sample.count)
                if abs(p.longitude) < 179.99 {
                    center.longitude = sample.reduce(0) { $0 + $1.longitude } / Double(sample.count)
                }
                // After a confirmed dwell, require a sustained departure. Keep the
                // anchor fixed so a slow journey cannot drag the resting area along.
                radius = min(55, max(32, radius * 1.4))
                while upper < points.count {
                    let outside = points[upper]
                    guard outside.timestamp - points[upper - 1].timestamp <= 1800 else { break }
                    if meters(center, outside) <= radius {
                        upper += 1
                        continue
                    }
                    // Bridge only brief local drift followed by a return. Preserve
                    // two consecutive fixes beyond 80 m, even on a short round trip.
                    var returned: Int?
                    for i in (upper + 1)..<min(upper + 4, points.count) {
                        if points[i].timestamp - points[upper - 1].timestamp > 150 { break }
                        if meters(center, points[i]) <= radius {
                            returned = i
                            break
                        }
                        if meters(center, outside) > 80 || meters(center, points[i]) > 80 { break }
                    }
                    guard let returned else { break }
                    upper = returned + 1
                }
                let last = points[upper - 1]
                stops.append(Stop(center: center, radius: radius, duration: last.timestamp - p.timestamp))
                accept(center, until: last.timestamp)
                suppressed += upper - index - 1
                index = upper
            } else {
                // Commit short runs together to bound work for dense stationary streams.
                for i in index..<upper {
                    accept(points[i], until: points[i].timestamp)
                    index += 1
                }
            }
        }
        flush()
    }
}
