import Foundation

/// Anzeigeformate (deutsch) für Größen, Daten und Limits.
enum Format {
    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }

    static func date(_ unix: Double) -> String {
        Date(timeIntervalSince1970: unix).formatted(date: .abbreviated, time: .shortened)
    }

    static func expiry(_ unix: Double, expired: Bool) -> String {
        if unix < 0 { return "unbegrenzt" }
        if expired { return "abgelaufen" }
        return "bis " + Date(timeIntervalSince1970: unix).formatted(date: .abbreviated, time: .omitted)
    }

    static func downloads(_ count: Int, max: Int) -> String {
        max > 0 ? "\(count)/\(max) Downloads" : "\(count) Downloads"
    }
}
