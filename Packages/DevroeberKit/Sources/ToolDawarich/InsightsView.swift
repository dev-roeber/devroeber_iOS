#if canImport(SwiftUI) && os(iOS)
import SwiftUI
import Charts
import DesignSystem

struct PeriodInsights: View {
    let model: DawarichModel
    let title: String
    @Environment(\.designTokens) private var tokens

    private func duration(_ seconds: Double?) -> String {
        guard let seconds else { return "–" }
        return Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], maximumUnitCount: 2)
            .locale(Locale(identifier: "de_DE")))
    }

    private func meters(_ value: Double?) -> String {
        value.map { $0.formatted(.number.precision(.fractionLength(0...1))) + " m" } ?? "–"
    }

    var body: some View {
        let t = model.track
        let q = t.quality
        SurfaceCard {
            VStack(alignment: .leading, spacing: 12) {
                Kicker("Lokale Auswertung · " + title)
                if let first = t.points.first, let last = t.points.last {
                    LabeledContent("GPS bereinigt", value: DawarichView.km(t.filtered.distanceKm))
                    LabeledContent("GPS roh", value: DawarichView.km(t.distanceKm))
                    if t.distanceKm > 0 {
                        LabeledContent("Abweichung zur Rohspur", value: (t.filtered.distanceKm / t.distanceKm - 1)
                            .formatted(.percent.precision(.fractionLength(1))))
                    }
                    LabeledContent("Ruhebereiche", value: t.filtered.stops.count.formatted())
                    LabeledContent("Geschätzte Ruhezeit", value: duration(t.filtered.stops.reduce(0) { $0 + $1.duration }))
                    if let journal = model.journal {
                        LabeledContent("Tage mit Journal", value: journal.days.count.formatted())
                        LabeledContent("Verschiedene Ortsnamen", value: journal.places.count.formatted())
                    }
                    Divider()
                    Text("Messpunkte nach Uhrzeit").font(.headline)
                    Chart(q.hourly.indices, id: \.self) { hour in
                        BarMark(x: .value("Stunde", hour), y: .value("Messpunkte", q.hourly[hour]))
                            .foregroundStyle(tokens.palette.cyan.gradient)
                    }
                    .chartXAxis { AxisMarks(values: [0, 4, 8, 12, 16, 20, 23]) }
                    .frame(height: 130)
                    Text("Gerätezeit · Häufige Messungen bedeuten nicht automatisch mehr Bewegung.")
                        .font(.caption).foregroundStyle(.secondary)
                    DisclosureGroup("GPS-Qualität und Lücken") {
                        VStack(spacing: 8) {
                            LabeledContent("Erste Messung", value: first.date.formatted())
                            LabeledContent("Letzte Messung", value: last.date.formatted())
                            LabeledContent("Gültige Punkte", value: t.points.count.formatted())
                            LabeledContent("Ungültige Punkte", value: t.rejected.formatted())
                            LabeledContent("Gefiltert / gebündelt", value: t.filtered.suppressed.formatted())
                            LabeledContent("Genauigkeit ≤ 10 m", value: "\(q.precise) von \(q.withAccuracy)")
                            LabeledContent("Genauigkeitsradius · Median", value: meters(q.accuracyMedian))
                            LabeledContent("Genauigkeitsradius · p95", value: meters(q.accuracyP95))
                            LabeledContent("Messabstand · Median", value: duration(q.medianInterval))
                            LabeledContent("Größter Abstand", value: duration(q.longestInterval))
                            LabeledContent("Lücken über 30 Min.", value: q.gapCount.formatted())
                            LabeledContent("Sprünge über 1.200 km/h", value: q.jumps.formatted())
                            Text("Nur gemeldete positive Radien zählen. 95 % davon liegen höchstens beim p95-Wert. Bei Stillstand kann der Tracker seltener messen.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } else { Text("Keine gültigen Messungen für diesen Zeitraum.") }
            }
            .font(.subheadline)
            .monospacedDigit()
        }
    }
}

struct APITelemetry: View {
    let model: DawarichModel
    var body: some View {
        if let m = model.fetch, let date = model.refreshed, let elapsed = model.elapsed {
            SurfaceCard {
                DisclosureGroup("Dawarich-API · letzter Abruf") {
                    VStack(spacing: 9) {
                        LabeledContent("Abgeschlossen", value: date.formatted(date: .abbreviated, time: .standard))
                        LabeledContent("Gesamtdauer", value: elapsed.formatted(.units(allowed: [.minutes, .seconds, .milliseconds], maximumUnitCount: 2)))
                        LabeledContent("Anfragen · Fehler", value: "\(m.requests) · \(m.failed)")
                        LabeledContent("Punktseiten", value: m.pointPages.formatted())
                        LabeledContent("Journalfenster", value: m.timelineWindows.formatted())
                        LabeledContent("Statistikabfragen", value: m.stats.formatted())
                        LabeledContent("Antwortdaten", value: ByteCountFormatter.string(fromByteCount: Int64(m.bytes), countStyle: .file))
                        if m.requests > 0 {
                            LabeledContent("Ø je Anfrage", value: (m.milliseconds / Double(m.requests)).formatted(.number.precision(.fractionLength(0))) + " ms")
                            LabeledContent("Langsamste Anfrage", value: m.slowest.formatted(.number.precision(.fractionLength(0))) + " ms")
                        }
                        Text("Gesamtzeit einschließlich Auswertung. Anfragen laufen teils parallel. Datenmenge nach Dekompression. Nur für diesen Abruf im Speicher.")
                            .foregroundStyle(.secondary).font(.caption)
                    }
                    .font(.subheadline).monospacedDigit()
                }
            }
        }
    }
}
#endif
