#if canImport(SwiftUI) && os(iOS)
import SwiftUI
import MapKit
import Charts
import Core
import ToolKit
import DesignSystem
import ToolChrome

/// Native Dawarich-Seite (U5, Design 5.4): Spur des Zeitraums auf der Karte, Strecke, letzter Punkt,
/// Jahresstatistik. Nur Anzeige; die App sendet keine Standorte.
struct DawarichView: View {
    let descriptor: ToolDescriptor
    let context: ToolContext
    @State private var model: DawarichModel
    @State private var keyInput = ""
    @State private var detail: MapDetail?
    @State private var confirmRemove = false
    @Environment(\.designTokens) private var tokens

    init(descriptor: ToolDescriptor, context: ToolContext) {
        self.descriptor = descriptor
        self.context = context
        _model = State(initialValue: DawarichModel(toolURL: descriptor.url,
                                                   store: KeychainDawarichKeyStore(host: descriptor.url.host ?? "dawarich")))
    }

    var body: some View {
        ToolPage(descriptor: descriptor, context: context, taglines: taglines, status: pageStatus) {
            if !model.hasKey || model.unauthorized {
                keyCard
            } else {
                HStack {
                    DatePicker("Kalendertag", selection: Binding(
                        get: { model.selectedDay ?? Date() },
                        set: { model.selectedDay = $0 }
                    ), in: ...Date(), displayedComponents: .date)
                    .labelsHidden()
                    if model.selectedDay != nil {
                        Button("Zurück zu " + model.range.rawValue) { model.selectedDay = nil }
                    }
                }
                if model.selectedDay == nil {
                    Picker("Zeitraum", selection: $model.range) {
                        ForEach(DawarichAPI.Range.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                if let error = model.errorText {
                    SurfaceCard {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .font(tokens.typography.caption)
                            .foregroundStyle(tokens.palette.coral)
                    }
                }
                if model.isLoading { ProgressView("Standortdaten laden …") }
                if model.errorText == nil && !model.points.isEmpty {
                    TrackMap(track: model.track, expand: {
                        detail = MapDetail(title: periodTitle, track: model.track)
                    })
                    .frame(height: 300)
                    .clipShape(.rect(cornerRadius: 16))
                    trackMetrics
                } else if model.loadedOnce && model.errorText == nil {
                    Text("Keine gültigen Punkte in diesem Zeitraum")
                }
                if model.loadedOnce {
                    journalCard
                    if let stats = model.stats { statsCard(stats) }
                    else { Text("Statistik derzeit nicht verfügbar") }
                }
            }
        } actions: {
            if model.hasKey && !model.unauthorized {
                ToolActionButton("Neu laden", systemImage: "arrow.clockwise", kind: .primary) {
                    Task { await model.reload() }
                }
                ToolActionButton("Key entfernen", systemImage: "key.slash", kind: .destructive) {
                    confirmRemove = true
                }
            }
        }
        .task { if model.hasKey && !model.loadedOnce { await model.reload() } }
        .refreshable { await model.reload() }
        .onChange(of: model.range) { Task { await model.reload() } }
        .onChange(of: model.selectedDay) { Task { await model.reload() } }
        .fullScreenCover(item: $detail) { item in
            NavigationStack {
                TrackMap(track: item.track)
                    .navigationTitle(item.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Fertig") { detail = nil }
                        }
                    }
            }
        }
        .confirmationDialog("API-Key von diesem iPhone entfernen?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Entfernen", role: .destructive) { model.removeKey() }
        }
    }

    private var taglines: [String] {
        var lines = ["nur Anzeige", "API-Key"]
        if model.loadedOnce, model.hasKey {
            lines.append("\(model.points.count) Punkte · \(periodTitle)")
        }
        return lines
    }

    private var pageStatus: ToolPageStatus? {
        if !model.hasKey { return ToolPageStatus(.unknown, "API-Key fehlt") }
        if model.unauthorized { return ToolPageStatus(.offline, "API-Key abgelehnt") }
        return nil
    }

    // MARK: API-Key

    private var keyCard: some View {
        SurfaceCard {
            VStack(alignment: .leading, spacing: tokens.spacing.s) {
                Kicker("API-Key")
                Text(model.unauthorized
                     ? "Dawarich hat den gespeicherten Key abgelehnt. Bitte den aktuellen Key eintragen."
                     : "Dawarich nutzt eine eigene Anmeldung. Den persönlichen API-Key findest du in Dawarich unter Konto/Einstellungen. Er bleibt nur im Schlüsselbund dieses iPhones.")
                    .font(tokens.typography.caption)
                    .foregroundStyle(tokens.palette.textSecondary)
                SecureField("API-Key", text: $keyInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(tokens.typography.metric)
                    .padding(tokens.spacing.s)
                    .background(tokens.palette.groundDeep, in: .rect(cornerRadius: 10))
                Button {
                    let key = keyInput
                    keyInput = ""
                    Task { await model.saveKey(key) }
                } label: {
                    Label("Speichern und laden", systemImage: "key").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .disabled(keyInput.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    // MARK: Karte

    private var periodTitle: String {
        model.selectedDay?.formatted(date: .abbreviated, time: .omitted) ?? model.range.rawValue
    }

    @ViewBuilder private var journalCard: some View {
        if let days = model.journal {
            if days.isEmpty { Text("Keine Aufenthalte oder Wege im Tagesjournal") }
            ForEach(days, id: \.date) { day in
                SurfaceCard {
                    VStack(alignment: .leading, spacing: tokens.spacing.s) {
                        Kicker("Tagesjournal · " + day.date)
                        ForEach(Array(day.entries.enumerated()), id: \.offset) { _, entry in
                            journalRow(entry)
                        }
                    }
                }
            }
        } else {
            Text("Tagesjournal derzeit nicht verfügbar")
        }
    }

    private func journalRow(_ entry: JournalEntry) -> some View {
        let visit = entry.type == "visit"
        let title = visit ? (entry.name ?? "Aufenthalt") : "Unterwegs"
        return DisclosureGroup {
            VStack(alignment: .leading) {
                if let start = entry.start, let end = entry.end {
                    Text(start.formatted() + " – " + end.formatted())
                    Text("Gesamtdauer · " + Duration.seconds(end.timeIntervalSince(start)).formatted(.units(allowed: [.hours, .minutes])))
                }
                if let km = entry.distance { Text("Gesamtstrecke · " + Self.km(km)) }
                if entry.status == "suggested" { Text("Vorgeschlagener Aufenthalt") }
                if entry.status == "declined" { Text("Abgelehnter Aufenthalt") }
                if let start = entry.start, let end = entry.end,
                   model.points.contains(where: { $0.date >= start && $0.date <= end }) {
                    Button("Ausschnitt auf Karte zeigen") {
                        detail = MapDetail(title: title, track: DawarichTrack(entry.points(in: model.track)))
                    }
                } else { Text("Keine GPS-Punkte im Ausschnitt") }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Label {
                VStack(alignment: .leading) {
                    Text(title)
                    if let start = entry.start, let end = entry.end {
                        Text(start.formatted(date: .omitted, time: .shortened) + " – " +
                             end.formatted(date: .omitted, time: .shortened))
                            .font(.caption.monospacedDigit())
                    }
                }
            } icon: {
                Image(systemName: visit ? "mappin.circle.fill" : "point.topleft.down.to.point.bottomright.curvepath")
                    .foregroundStyle(visit ? tokens.palette.gold : tokens.palette.cyan)
            }
        }
    }

    private var trackMetrics: some View {
        SurfaceCard {
            VStack(alignment: .leading, spacing: tokens.spacing.s) {
                HStack(alignment: .top) {
                    Metric(Self.km(model.distanceKm), label: "GPS-Strecke", color: tokens.palette.cyan)
                    Spacer()
                    Metric("\(model.points.count)", label: "Punkte",
                           color: tokens.palette.text)
                    Spacer()
                    Metric(model.lastPoint.map { $0.date.formatted(date: .omitted, time: .shortened) } ?? "–",
                           label: "letzter Punkt", color: tokens.palette.gold)
                }
                if let last = model.lastPoint {
                    Text(lastLine(last))
                        .font(tokens.typography.meta)
                        .foregroundStyle(tokens.palette.textMuted)
                }
                Text("GPS-Schätzung ohne Lücken über 30 Min. und Sprünge über 1.200 km/h")
                    .font(tokens.typography.meta)
                if model.track.rejected > 0 {
                    Text("\(model.track.rejected) ungültige Messungen ausgelassen")
                }
            }
        }
    }

    private func lastLine(_ point: DawarichAPI.Point) -> String {
        var parts = [point.date.formatted(date: .abbreviated, time: .shortened)]
        if let place = [point.city, point.country].compactMap({ $0 }).first(where: { !$0.isEmpty }) { parts.append(place) }
        if let accuracy = point.accuracy { parts.append("± \(Int(accuracy)) m") }
        if let battery = point.battery, battery >= 0 { parts.append("Akku \(Int(battery)) %") }
        return parts.joined(separator: " · ")
    }

    // MARK: Statistik

    private func statsCard(_ stats: DawarichAPI.Stats) -> some View {
        let year = Calendar.current.component(.year, from: Date())
        let current = stats.yearlyStats.first { $0.year == year }
        return SurfaceCard {
            VStack(alignment: .leading, spacing: tokens.spacing.s) {
                Kicker("Statistik · Dawarich")
                HStack(alignment: .top) {
                    Metric(Self.km(stats.totalDistanceKm), label: "gesamt", color: tokens.palette.text)
                    Spacer()
                    Metric("\(Int(stats.totalCountriesVisited))", label: "Länder", color: tokens.palette.mint)
                    Spacer()
                    Metric("\(Int(stats.totalCitiesVisited))", label: "Städte", color: tokens.palette.mint)
                }
                if let current {
                    Text("\(String(year)): \(Self.km(current.totalDistanceKm)) je Monat")
                        .font(tokens.typography.meta)
                        .foregroundStyle(tokens.palette.textMuted)
                    MonthChart(values: current.months)
                        .frame(height: 110)
                }
            }
        }
    }

    static func km(_ value: Double) -> String {
        let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(value < 100 ? 1 : 0))
        return value.formatted(format) + " km"
    }
}

private struct MonthChart: View {
    let values: [Double]
    @Environment(\.designTokens) private var tokens
    private static let labels = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]

    var body: some View {
        Chart {
            ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                BarMark(x: .value("Monat", "\(index)"), y: .value("km", value))
                    .foregroundStyle(tokens.palette.cyan.gradient)
            }
        }
        .chartXAxis {
            AxisMarks { value in
                AxisValueLabel {
                    if let raw = value.as(String.self), let index = Int(raw) { Text(Self.labels[index]) }
                }
            }
        }
        .chartYAxis { AxisMarks(position: .leading) }
    }
}

/// Native Dawarich-Seite statt Web-Oberfläche.
public struct DawarichToolFactory: ToolModuleFactory {
    public let name = "dawarich"
    public init() {}
    public func canHandle(_ descriptor: ToolDescriptor) -> Bool { descriptor.id == "dawarich" }
    public func makeModule(for descriptor: ToolDescriptor) -> any ToolModule { DawarichModule(descriptor: descriptor) }
}

struct DawarichModule: ToolModule {
    let descriptor: ToolDescriptor
    @MainActor func makeRootView(context: ToolContext) -> AnyView {
        AnyView(DawarichView(descriptor: descriptor, context: context))
    }
}
#endif
