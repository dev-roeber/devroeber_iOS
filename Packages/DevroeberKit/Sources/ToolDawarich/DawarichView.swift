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

    private struct Selection: Equatable {
        let range: DawarichAPI.Range
        let day: Date?
    }

    private enum SectionMode: String, CaseIterable {
        case map = "Karte", history = "Verlauf", places = "Orte", stats = "Statistik"
    }

    @State private var section = SectionMode.map
    @State private var layers = Layers()
    @Environment(\.scenePhase) private var phase

    private var live: Bool {
        model.selectedDay == nil && model.range == .live && model.hasKey && !model.unauthorized
    }

    var body: some View {
        ToolPage(descriptor: descriptor, context: context, status: pageStatus, compactControls: true) {
            if !model.hasKey || model.unauthorized {
                keyCard
            } else {
                GlassSelection("Ansicht", selection: $section, values: SectionMode.allCases) { $0.rawValue }
                if section == .stats {
                    if let stats = model.stats { statsCard(stats) }
                    else if model.loadedOnce { Text("Statistik derzeit nicht verfügbar") }
                } else {
                    periodControls
                    if let error = model.errorText {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(tokens.palette.coral)
                    }
                    content
                }
                if model.isLoading && !model.loadedOnce {
                    ProgressView("Standortdaten laden …")
                }
            }
        } actions: {
            if model.hasKey {
                Button("Neu laden", systemImage: "arrow.clockwise") { Task { await model.reload() } }
                Button("API-Key entfernen", systemImage: "key.slash", role: .destructive) { confirmRemove = true }
            }
        }
        .environment(\.locale, Locale(identifier: "de_DE"))
        .task { if model.hasKey && !model.loadedOnce { await model.reload() } }
        .refreshable { await model.reload() }
        .onChange(of: Selection(range: model.range, day: model.selectedDay)) {
            Task { await model.reload() }
        }
        .task(id: live && phase == .active && section != .stats) {
            guard live && phase == .active && section != .stats else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(30)) } catch { return }
                guard live, phase == .active, !Task.isCancelled else { return }
                await model.reload(automatic: true)
            }
        }
        .fullScreenCover(item: $detail) { item in
            NavigationStack {
                TrackMap(track: item.snapshot ?? model.track, layers: $layers)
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

    private var periodControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Menu {
                    ForEach(DawarichAPI.Range.allCases) { value in
                        Button {
                            model.selectedDay = nil
                            model.range = value
                        } label: {
                            if model.selectedDay == nil && model.range == value {
                                Label(value.rawValue, systemImage: "checkmark")
                            } else { Text(value.rawValue) }
                        }
                    }
                } label: {
                    Label(model.selectedDay == nil ? model.range.rawValue : "Zeitraum",
                          systemImage: live ? "dot.radiowaves.left.and.right" : "clock")
                }
                .buttonStyle(.glass)
                Spacer()
                DatePicker("Kalendertag", selection: Binding(
                    get: { model.selectedDay ?? Date() },
                    set: { model.selectedDay = $0 }
                ), in: ...Date(), displayedComponents: .date)
                .labelsHidden()
                .environment(\.locale, Locale(identifier: "de_DE"))
                if model.isLoading { ProgressView().controlSize(.small) }
            }
            if live {
                Text("Letzte Stunde · Serverabfrage alle 30 Sekunden im Vordergrund")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch section {
        case .map:
            if !model.points.isEmpty {
                GlassSelection("Spur", selection: $layers.raw, values: [false, true]) {
                    $0 ? "Rohdaten" : "Bereinigt"
                }
                TrackMap(track: model.track, layers: $layers, expand: {
                    detail = MapDetail(title: periodTitle, snapshot: nil)
                })
                .frame(height: 320)
                .clipShape(.rect(cornerRadius: 16))
                trackMetrics
            } else if model.loadedOnce && model.errorText == nil {
                Text("Keine gültigen Punkte in diesem Zeitraum")
            }
        case .history, .places:
            if let journal = model.journal {
                JournalList(journal: journal, track: model.track, places: section == .places, detail: $detail)
            } else if model.loadedOnce { Text("Tagesjournal derzeit nicht verfügbar") }
        case .stats: EmptyView()
        }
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

    private var trackMetrics: some View {
        SurfaceCard {
            VStack(alignment: .leading, spacing: tokens.spacing.s) {
                HStack(alignment: .top) {
                    Metric(Self.km(layers.raw ? model.distanceKm : model.track.filtered.distanceKm), label: "GPS-Strecke", color: tokens.palette.cyan)
                    Spacer()
                    Metric("\(model.points.count.formatted(.number.locale(Locale(identifier: "de_DE"))))", label: "Punkte",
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
                if let last = model.lastPoint {
                    TimelineView(.periodic(from: .now, by: 30)) { _ in
                        Text("Letzte Messung · \(last.date, style: .relative)")
                            .environment(\.locale, Locale(identifier: "de_DE"))
                            .font(.caption)
                            .foregroundStyle(tokens.palette.mint)
                    }
                }
                if !layers.raw {
                    Text("Ruhebereiche · \(model.track.filtered.stops.count)   ·   \(model.track.filtered.suppressed) Punkte zusammengefasst oder gefiltert")
                        .font(.caption)
                }
                DisclosureGroup("Wie wird die Strecke geschätzt?") {
                    Text("Beide Ansichten trennen Lücken über 30 Minuten und Sprünge über 1.200 km/h. Bereinigt werden zusätzlich einzelne Ausreißer und räumlich enge Gruppen ab drei Minuten gefiltert. Kurze Wege können dabei entfallen. Gold zeigt Ruhebereiche, Cyan die Genauigkeit der letzten Messung.")
                        .font(.caption)
                }
                if model.track.rejected > 0 {
                    Text("\(model.track.rejected) ungültige Messungen ausgelassen")
                }
            }
        }
    }

    private func lastLine(_ point: DawarichAPI.Point) -> String {
        var parts = [point.date.formatted(date: .abbreviated, time: .shortened)]
        if let place = [point.city, point.country].compactMap({ $0 }).first(where: { !$0.isEmpty }) { parts.append(place) }
        if let accuracy = point.accuracy, accuracy >= 0, accuracy < 10000000 { parts.append("± \(Int(accuracy)) m") }
        if let battery = point.battery, battery >= 0, battery <= 100 { parts.append("Akku \(Int(battery)) %") }
        return parts.joined(separator: " · ")
    }

    // MARK: Statistik

    private func statsCard(_ stats: DawarichAPI.Stats) -> some View {
        let year = Calendar.current.component(.year, from: Date())
        let current = stats.yearlyStats.first { $0.year == year }
        return SurfaceCard {
            VStack(alignment: .leading, spacing: tokens.spacing.s) {
                Kicker("Dawarich · Gesamter Zeitraum")
                HStack(alignment: .top) {
                    Metric(Self.km(stats.totalDistanceKm), label: "gesamt", color: tokens.palette.text)
                    Spacer()
                    Metric(Int(stats.totalCountriesVisited).formatted(.number.locale(Locale(identifier: "de_DE"))), label: stats.totalCountriesVisited == 1 ? "Land" : "Länder", color: tokens.palette.mint)
                    Spacer()
                    Metric(Int(stats.totalCitiesVisited).formatted(.number.locale(Locale(identifier: "de_DE"))), label: stats.totalCitiesVisited == 1 ? "Stadt" : "Städte", color: tokens.palette.mint)
                }
                Text("Serverwerte · unabhängig vom lokalen GPS-Filter").font(.caption).foregroundStyle(.secondary)
                if let current {
                    Text("\(String(year)): \(Self.km(current.totalDistanceKm)) insgesamt")
                    Text("Monatliche Verteilung")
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
        return value.formatted(format.locale(Locale(identifier: "de_DE"))) + " km"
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
