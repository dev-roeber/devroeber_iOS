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
    @State private var position: MapCameraPosition = .automatic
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
                Picker("Zeitraum", selection: $model.range) {
                    ForEach(DawarichAPI.Range.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                if let error = model.errorText {
                    SurfaceCard {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .font(tokens.typography.caption)
                            .foregroundStyle(tokens.palette.coral)
                    }
                }
                mapCard
                trackMetrics
                if let stats = model.stats { statsCard(stats) }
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
        .onChange(of: model.range) { _, _ in
            position = .automatic
            Task { await model.reload() }
        }
        .confirmationDialog("API-Key von diesem iPhone entfernen?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Entfernen", role: .destructive) { model.removeKey() }
        }
    }

    private var taglines: [String] {
        var lines = ["nur Anzeige", "API-Key"]
        if model.loadedOnce, model.hasKey {
            lines.append("\(model.points.count) Punkte · \(model.range.rawValue)")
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

    private var coordinates: [CLLocationCoordinate2D] {
        model.points.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
    }

    private var mapCard: some View {
        ZStack {
            Map(position: $position, interactionModes: [.pan, .zoom]) {
                if coordinates.count > 1 {
                    MapPolyline(coordinates: coordinates)
                        .stroke(tokens.palette.cyan, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                if let first = coordinates.first, coordinates.count > 1 {
                    Annotation("Start", coordinate: first) {
                        Circle().fill(tokens.palette.gold).frame(width: 10, height: 10)
                    }
                }
                if let last = coordinates.last {
                    Annotation("Zuletzt", coordinate: last) {
                        Circle().fill(tokens.palette.signalRed)
                            .frame(width: 14, height: 14)
                            .overlay(Circle().stroke(.white, lineWidth: 2))
                    }
                }
            }
            .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
            .colorScheme(.dark)
            if model.isLoading && model.points.isEmpty {
                ProgressView()
            } else if model.loadedOnce && model.points.isEmpty {
                Text("Keine Punkte in diesem Zeitraum")
                    .font(tokens.typography.caption)
                    .padding(tokens.spacing.s)
                    .background(.ultraThinMaterial, in: .capsule)
            }
        }
        .frame(height: 300)
        .clipShape(.rect(cornerRadius: 16))
        .accessibilityLabel("Karte mit \(model.points.count) Punkten")
    }

    private var trackMetrics: some View {
        SurfaceCard {
            VStack(alignment: .leading, spacing: tokens.spacing.s) {
                HStack(alignment: .top) {
                    Metric(Self.km(model.distanceKm), label: "Strecke", color: tokens.palette.cyan)
                    Spacer()
                    Metric("\(model.points.count)", label: model.truncated ? "Punkte (gekürzt)" : "Punkte",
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
                if model.truncated {
                    Text("Mehr als \(DawarichAPI.pageSize * DawarichAPI.maxPages) Punkte: Spur zeigt die ersten davon.")
                        .font(tokens.typography.meta)
                        .foregroundStyle(tokens.palette.amber)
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
