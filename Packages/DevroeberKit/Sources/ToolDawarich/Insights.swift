import Foundation

/// Aggregate only. Never store endpoints with query strings, headers or response contents.
actor FetchMetrics {
    struct Result: Sendable {
        var requests = 0
        var failed = 0
        var bytes = 0
        var milliseconds = 0.0
        var slowest = 0.0
        var pointPages = 0
        var timelineWindows = 0
        var stats = 0
    }

    private(set) var result = Result()

    func record(resource: String, bytes: Int, duration: Duration, ok: Bool) {
        let c = duration.components
        let ms = Double(c.seconds) * 1000 + Double(c.attoseconds) / 1e15
        result.requests += 1
        if !ok { result.failed += 1 }
        result.bytes += bytes
        result.milliseconds += ms
        result.slowest = max(result.slowest, ms)
        switch resource {
        case "points": result.pointPages += 1
        case "timeline": result.timelineWindows += 1
        case "stats": result.stats += 1
        default: break
        }
    }
}

struct TrackQuality: Sendable {
    private(set) var gapCount = 0
    private(set) var longestInterval: Double?
    private(set) var medianInterval: Double?
    private(set) var accuracyMedian: Double?
    private(set) var accuracyP95: Double?
    private(set) var precise = 0
    private(set) var withAccuracy = 0
    private(set) var jumps = 0
    private(set) var hourly = Array(repeating: 0, count: 24)

    init(_ points: [DawarichAPI.Point], calendar: Calendar = .current) {
        var intervals = [Double]()
        var accuracy = [Double]()
        var last: DawarichAPI.Point?
        for point in points {
            hourly[calendar.component(.hour, from: point.date)] += 1
            if let value = point.accuracy, value.isFinite, value > 0 {
                accuracy.append(value)
                if value <= 10 { precise += 1 }
            }
            if let last {
                let elapsed = point.timestamp - last.timestamp
                intervals.append(elapsed)
                if elapsed > 1800 { gapCount += 1 }
                else if DawarichAPI.haversineKm(last, point) * 3 > elapsed { jumps += 1 }
            }
            last = point
        }
        intervals.sort()
        accuracy.sort()
        withAccuracy = accuracy.count
        longestInterval = intervals.last
        medianInterval = Self.median(intervals)
        accuracyMedian = Self.median(accuracy)
        if !accuracy.isEmpty { accuracyP95 = accuracy[Int(ceil(Double(accuracy.count) * 0.95)) - 1] }
    }

    private static func median(_ values: [Double]) -> Double? {
        let n = values.count
        return n > 0 ? (values[(n - 1) / 2] + values[n / 2]) / 2 : nil
    }
}
