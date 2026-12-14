#if canImport(SwiftUI) && os(iOS)
import SwiftUI
import DesignSystem

struct JournalList: View {
    let journal: Journal
    let track: DawarichTrack
    let places: Bool
    @Binding var detail: MapDetail?
    @Environment(\.designTokens) private var tokens
    @State private var count = 14
    private let locale = Locale(identifier: "de_DE")

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if places {
                Text("Ortsnamen von Dawarich können ein Geschäft im selben Gebäude bezeichnen. GPS erkennt kein Stockwerk und bestätigt keinen Besuch.")
                    .font(.footnote).foregroundStyle(.secondary)
                if journal.places.isEmpty { Text("Keine Orte in diesem Zeitraum") }
                ForEach(journal.places.prefix(count)) { place in
                    SurfaceCard {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(place.id).font(.headline)
                            Text((place.visits == 1 ? "1 Eintrag" : "\(place.visits) Einträge") + " · zuletzt " + dayTitle(place.last))
                                .font(.caption)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            } else {
                if journal.days.isEmpty { Text("Keine Aufenthalte oder Wege in diesem Zeitraum") }
                ForEach(journal.days.prefix(count)) { day in
                    JournalDayCard(day: day, title: dayTitle(day.id), track: track,
                                   initiallyOpen: day.id == journal.days.first?.id, detail: $detail)
                }
            }
            if count < (places ? journal.places.count : journal.days.count) {
                Button("Weitere anzeigen") { count += 14 }.buttonStyle(.glass)
            }
        }
        .environment(\.locale, locale)
    }

    private func dayTitle(_ date: Date) -> String {
        date.formatted(Date.FormatStyle().weekday(.wide).day().month(.wide).year().locale(locale))
    }
}

private struct JournalDayCard: View {
    let day: Journal.Day
    let title: String
    let track: DawarichTrack
    let initiallyOpen: Bool
    @Binding var detail: MapDetail?
    @State private var expanded: Bool?
    @Environment(\.designTokens) private var tokens

    var body: some View {
        SurfaceCard {
            DisclosureGroup(isExpanded: Binding(get: { expanded ?? initiallyOpen }, set: { expanded = $0 })) {
                ForEach(day.rows) { row in
                    DisclosureGroup {
                        details(row)
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(row.title)
                                if row.visit && row.suggested {
                                    Text("Ortsvorschlag").font(.caption).foregroundStyle(tokens.palette.gold)
                                }
                                Text(times(row)).font(.caption.monospacedDigit())
                                    .foregroundStyle(tokens.palette.textSecondary)
                            }
                        } icon: {
                            Image(systemName: row.visit ? "mappin.circle.fill" : "point.topleft.down.to.point.bottomright.curvepath")
                                .foregroundStyle(row.visit ? tokens.palette.gold : tokens.palette.cyan)
                        }
                    }
                    .padding(.vertical, 6)
                }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Kicker(title)
                    Text(day.rows.count == 1 ? "1 Eintrag" : "\(day.rows.count) Einträge")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func times(_ row: Journal.Row) -> String {
        let clock = Date.FormatStyle().hour().minute().locale(Locale(identifier: "de_DE"))
        let end = row.endsAtMidnight ? "24:00" : row.end.formatted(clock)
        let duration = row.seconds < 60 ? "< 1 Min." : Duration.seconds(row.seconds.rounded()).formatted(.units(allowed: [.hours, .minutes]).locale(Locale(identifier: "de_DE")))
        var text = row.start.formatted(clock) + " – " + end + " · " + duration
        if let distance = row.portionKm {
            text += (row.partial ? " · ca. " : " · ") + (distance < 0.1 ? "< 100 m" : DawarichView.km(distance))
        }
        return text
    }

    private func details(_ row: Journal.Row) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if row.partial {
                Text("Gesamt · \(row.fullStart.formatted()) – \(row.fullEnd.formatted())")
                Text("Gesamtdauer · " + Duration.seconds(row.fullEnd.timeIntervalSince(row.fullStart)).formatted(.units(allowed: [.hours, .minutes])))
                if let km = row.km { Text("Gesamtstrecke · " + DawarichView.km(km) + " · Tagesanteil nach Zeit geschätzt") }
            }
            if row.suggested { Text("Der Ortsvorschlag ist unbestätigt. GPS unterscheidet keine Stockwerke.") }
            if row.slice(track.points).isEmpty {
                Text("Keine Messpunkte für diesen Abschnitt")
            } else {
                Button("Auf Karte zeigen", systemImage: "map") {
                    detail = MapDetail(title: row.title, snapshot: DawarichTrack(Array(row.slice(track.points))))
                }
                .buttonStyle(.glass)
            }
        }
        .font(.footnote)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
#endif
