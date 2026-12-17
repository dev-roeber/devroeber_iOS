import SwiftUI
import Core
import DesignSystem

struct TelemetryDetails: View {
    let series: TelemetrySeries
    let now: Date
    @State private var hours = 24

    private func milliseconds(_ value: Double?) -> String {
        value.map { $0.formatted(.number.precision(.fractionLength(0...1))) + " ms" } ?? "–"
    }

    var body: some View {
        let info = series.summary(now: now, hours: hours)
        DisclosureGroup("Messwerte und Abdeckung") {
            VStack(alignment: .leading, spacing: 10) {
                GlassSelection("Zeitraum", selection: $hours, values: [1, 6, 24]) { "\($0) h" }
                LabeledContent("Halbstunden mit Daten", value: "\(info.measured) von \(info.fields)")
                LabeledContent("Prüfungen", value: info.samples.formatted())
                if info.samples > 0 {
                    LabeledContent("Online · Eingeschränkt", value: "\(info.online) · \(info.degraded)")
                    LabeledContent("Offline · Gestoppt", value: "\(info.failures) · \(info.stopped)")
                    LabeledContent("Status unbekannt", value: info.unknown.formatted())
                    if info.historical > 0 {
                        LabeledContent("Ohne Statusdetails", value: info.historical.formatted())
                    }
                    if let date = info.lastDate {
                        Divider()
                        LabeledContent("Letzte Prüfung", value: date.formatted(date: .abbreviated, time: .standard))
                        if let status = info.lastStatus { LabeledContent("HTTP-Status", value: String(status)) }
                        LabeledContent("Letzte Antwort", value: milliseconds(info.lastLatency))
                    }
                    Divider()
                    LabeledContent("Antwortzeiten", value: info.latencies.formatted())
                    if info.latencies > 0 {
                        LabeledContent("Minimum · Maximum", value: milliseconds(info.minimum) + " · " + milliseconds(info.maximum))
                        LabeledContent("Mittelwert", value: milliseconds(info.average))
                        LabeledContent("Median", value: milliseconds(info.median))
                        LabeledContent("95. Perzentil", value: milliseconds(info.p95))
                    }
                }
                Text("Hub-Prüfungen während der App-Nutzung. Der Zeitraum umfasst die laufende und vorherige halbe Stunden. Pro Feld bleiben bis zu 60 Zeiten gespeichert. Leere Felder belegen keinen Ausfall.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .font(.subheadline)
            .monospacedDigit()
            .padding(.top, 8)
        }
    }
}
