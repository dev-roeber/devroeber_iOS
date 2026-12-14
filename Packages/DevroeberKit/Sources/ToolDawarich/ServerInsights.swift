#if canImport(SwiftUI) && os(iOS)
import SwiftUI
import DesignSystem
import Charts

struct ServerInsights: View {
    let stats: DawarichAPI.Stats
    @State private var selectedYear: Int?
    @State private var month: Int?
    @Environment(\.designTokens) private var tokens
    private let names = ["Januar", "Februar", "März", "April", "Mai", "Juni",
                         "Juli", "August", "September", "Oktober", "November", "Dezember"]

    private func count(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0)).locale(Locale(identifier: "de_DE")))
    }

    var body: some View {
        let years = stats.yearlyStats.sorted { $0.year > $1.year }
        SurfaceCard {
            VStack(alignment: .leading, spacing: 12) {
                Kicker("Dawarich · Alle Jahre")
                LabeledContent("Gesamtstrecke", value: DawarichView.km(stats.totalDistanceKm))
                LabeledContent("Standortpunkte", value: count(stats.totalPointsTracked))
                if let geo = stats.totalReverseGeocodedPoints {
                    LabeledContent("Mit Ortszuordnung", value: count(geo))
                    if stats.totalPointsTracked > 0 {
                        LabeledContent("Anteil mit Ortszuordnung", value: (geo / stats.totalPointsTracked).formatted(.percent.precision(.fractionLength(1))))
                    }
                }
                LabeledContent("Länder · Städte", value: count(stats.totalCountriesVisited) + " · " + count(stats.totalCitiesVisited))
                Text("Serverwerte sind unabhängig vom Zeitraum oben und vom lokalen GPS-Filter.")
                    .font(.caption).foregroundStyle(.secondary)
                if let year = years.first(where: { $0.year == selectedYear }) ?? years.first {
                    Divider()
                    Menu {
                        ForEach(years) { item in
                            Button(String(item.year)) {
                                selectedYear = item.year
                                month = nil
                            }
                        }
                    } label: {
                        Label("Jahr " + String(year.year), systemImage: "calendar")
                    }
                    .buttonStyle(.glass)
                    yearDetails(year, previous: years.first { $0.year == year.year - 1 })
                }
            }
            .font(.subheadline)
            .monospacedDigit()
        }
    }

    @ViewBuilder private func yearDetails(_ year: DawarichAPI.Stats.Year, previous: DawarichAPI.Stats.Year?) -> some View {
        LabeledContent("Jahresstand", value: DawarichView.km(year.totalDistanceKm))
        LabeledContent("Länder · Städte", value: count(year.totalCountriesVisited) + " · " + count(year.totalCitiesVisited))
        if let previous {
            LabeledContent("Gesamtes Vorjahr", value: DawarichView.km(previous.totalDistanceKm))
        }
        let keys = DawarichAPI.Stats.Year.monthKeys
        let values = year.months
        Chart(values.indices, id: \.self) { i in
            BarMark(x: .value("Monat", i + 1), y: .value("Kilometer", values[i]))
                .foregroundStyle(month == i + 1 ? tokens.palette.gold : tokens.palette.cyan)
        }
        .chartXAxis { AxisMarks(values: Array(1...12)) }
        .chartXSelection(value: $month)
        .frame(height: 160)
        HStack {
            Menu {
                ForEach(names.indices, id: \.self) { i in
                    Button(names[i]) { month = i + 1 }
                }
            } label: { Label("Monat wählen", systemImage: "chart.bar") }
            .buttonStyle(.glass)
        }
        let fallback = keys.indices.last { year.monthlyDistanceKm[keys[$0]] != nil && values[$0] > 0 } ?? 0
        let index = min(11, max(0, (month ?? (fallback + 1)) - 1))
        LabeledContent(names[index], value: year.monthlyDistanceKm[keys[index]].map(DawarichView.km) ?? "Keine Daten")
        if let old = previous?.monthlyDistanceKm[keys[index]] {
            LabeledContent("Vorjahresmonat", value: DawarichView.km(old))
        }
        Text("Monatswerte in km. Laufende Monate und Jahre sind unvollständig.")
            .font(.caption).foregroundStyle(.secondary)
    }
}
#endif
