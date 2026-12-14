#if canImport(SwiftUI) && os(iOS)
import SwiftUI
import Charts
import Core
import ToolKit
import DesignSystem
import ToolChrome

/// Native Server-Monitor-Seite (U11): Last, Speicher, Netz, Verlauf (Netdata, 1–24 h), Dienste, Container,
/// Prozesse, Schnittstellen, Datenträger. Nur lesend; das Terminal ist noch nicht eingebaut.
struct MonitorView: View {
    let descriptor: ToolDescriptor
    let context: ToolContext
    @State private var model: MonitorModel
    @Environment(\.designTokens) private var tokens
    @Environment(\.scenePhase) private var scenePhase

    init(descriptor: ToolDescriptor, context: ToolContext) {
        self.descriptor = descriptor
        self.context = context
        _model = State(initialValue: MonitorModel(api: context.api, toolURL: descriptor.url))
    }

    var body: some View {
        ToolPage(descriptor: descriptor, context: context, taglines: taglines, status: pageStatus,
                 telemetryNote: model.services.isEmpty ? nil : "\(model.services.count) Dienste") {
                if let failure = model.failure {
                    problem(failure.errorDescription ?? "Fehler", tailnet: failure == .needsTailnet || {
                        if case .unreachable = failure { return true } else { return false }
                    }())
                } else if let other = model.otherError {
                    problem(other, tailnet: false)
                }
                if let summary = model.summary {
                    overview(summary)
                    historyCard
                    Picker("Bereich", selection: $model.section) {
                        ForEach(MonitorModel.Section.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: model.section) { Task { await model.refreshSection() } }
                    sectionContent(summary)
                } else if model.failure == nil {
                    ProgressView().frame(maxWidth: .infinity)
                }
        } actions: {
            ToolActionButton("Prozesse", systemImage: "cpu") {
                model.section = .processes
                Task { await model.refreshSection() }
            }
            ToolActionButton("Container", systemImage: "shippingbox") {
                model.section = .containers
                Task { await model.refreshSection() }
            }
            ToolActionButton("Dienste", systemImage: "gearshape.2", kind: .primary) {
                model.section = .services
                Task { await model.refreshSection() }
            }
        }
        .refreshable { await model.refreshAll() }
        .task { model.start() }
        .onDisappear { model.stop() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.start() } else { model.stop() }
        }
    }

    /// Kurzangaben laut Design 5.3: Host, Netdata, Laufzeit.
    private var taglines: [String] {
        guard let s = model.summary else { return ["Tailnet"] }
        return [s.host, s.kernel.map { "Kernel \($0)" }, s.uptimeSeconds.map { "Uptime \(Self.duration($0))" }]
            .compactMap { $0 }
    }

    /// Ohne Tailnet ist der Monitor nicht erreichbar, auch wenn das Dashboard „läuft“ meldet.
    private var pageStatus: ToolPageStatus? {
        if model.failure != nil { return ToolPageStatus(.offline, "getrennt") }
        return model.summary == nil ? nil : ToolPageStatus(.online, "verbunden")
    }

    private func problem(_ text: String, tailnet: Bool) -> some View {
        SurfaceCard(padding: tokens.spacing.m) {
            Label(text, systemImage: tailnet ? "network.slash" : "exclamationmark.triangle.fill")
                .font(tokens.typography.caption)
                .foregroundStyle(tokens.palette.coral)
        }
    }

    private func overview(_ s: MonitorAPI.Summary) -> some View {
        SurfaceCard {
            VStack(alignment: .leading, spacing: tokens.spacing.m) {
                HStack(alignment: .top) {
                    Metric("\(Int(s.cpu.percent.rounded())) %", label: "CPU · \(s.cpu.cores ?? 0) Kerne",
                           color: color(s.cpu.percent), large: true)
                    Spacer()
                    Metric("\(Int(s.memory.percent.rounded())) %", label: "RAM · \(Self.bytes(s.memory.total))",
                           color: color(s.memory.percent), large: true)
                }
                if let cores = s.cpu.perCore, !cores.isEmpty {
                    HStack(alignment: .bottom, spacing: 2) {
                        ForEach(Array(cores.enumerated()), id: \.offset) { _, value in
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(color(value))
                                .frame(height: max(2, 28 * value / 100))
                                .frame(maxWidth: .infinity, maxHeight: 28, alignment: .bottom)
                        }
                    }
                    .frame(height: 28)
                    .accessibilityLabel("Last je Kern")
                }
                HStack(alignment: .top) {
                    Metric(String(format: "%.2f", s.load.one), label: "Load 1m")
                    Spacer()
                    Metric(String(format: "%.2f", s.load.fifteen), label: "Load 15m")
                    Spacer()
                    Metric(s.cpu.temperatureC.map { "\(Int($0)) °C" } ?? "–", label: "Temp")
                    Spacer()
                    Metric(model.rxRate.map { Self.bytes($0) + "/s" } ?? "–", label: "Netz ↓")
                    Spacer()
                    Metric(model.txRate.map { Self.bytes($0) + "/s" } ?? "–", label: "Netz ↑")
                }
                if let total = s.memory.swapTotal, total > 0 {
                    Text("Swap \(Self.bytes(s.memory.swapUsed ?? 0)) / \(Self.bytes(total))")
                        .font(tokens.typography.meta).foregroundStyle(tokens.palette.textMuted)
                }
            }
        }
    }

    private var historyCard: some View {
        SurfaceCard(padding: tokens.spacing.m) {
            VStack(alignment: .leading, spacing: tokens.spacing.s) {
                HStack {
                    Kicker(historyTitle)
                    Spacer()
                    if model.historyLoading { ProgressView().controlSize(.mini) }
                }
                Picker("Zeitraum", selection: $model.historyRange) {
                    ForEach(MonitorHistory.Range.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .onChange(of: model.historyRange) { Task { await model.loadHistory() } }
                if model.cpuHistory.count < 2 {
                    Text("Sammle Messwerte …").font(tokens.typography.meta).foregroundStyle(tokens.palette.textMuted)
                } else {
                    loadChart
                    networkChart
                }
            }
        }
    }

    private var historyTitle: String {
        switch model.historySource {
        case "netdata": "Verlauf \(model.historyRange.rawValue) · Netdata"
        case "live": "Verlauf seit Dienststart · ohne Netdata"
        default: "Verlauf seit Öffnen"
        }
    }

    private var loadChart: some View {
        Chart {
            ForEach(model.cpuHistory) { point in
                LineMark(x: .value("Zeit", point.time), y: .value("%", point.value), series: .value("Wert", "CPU"))
                    .foregroundStyle(tokens.palette.cyan)
            }
            ForEach(model.memoryHistory) { point in
                LineMark(x: .value("Zeit", point.time), y: .value("%", point.value), series: .value("Wert", "RAM"))
                    .foregroundStyle(tokens.palette.gold)
            }
        }
        .chartYScale(domain: 0...100)
        .chartYAxis { AxisMarks(values: [0, 50, 100]) }
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
        .chartLegend(.hidden)
        .frame(height: 110)
        .overlay(alignment: .topLeading) { legend([("CPU", tokens.palette.cyan), ("RAM", tokens.palette.gold)]) }
        .accessibilityLabel("CPU und RAM in Prozent, \(model.historyRange.rawValue)")
    }

    @ViewBuilder
    private var networkChart: some View {
        if model.rxHistory.count > 1 {
            Chart {
                ForEach(model.rxHistory) { point in
                    AreaMark(x: .value("Zeit", point.time), y: .value("B/s", point.value), series: .value("Richtung", "↓"))
                        .foregroundStyle(tokens.palette.mint.opacity(0.35))
                }
                ForEach(model.txHistory) { point in
                    LineMark(x: .value("Zeit", point.time), y: .value("B/s", point.value), series: .value("Richtung", "↑"))
                        .foregroundStyle(tokens.palette.cyanLight)
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine()
                    AxisValueLabel { if let v = value.as(Double.self) { Text(Self.bytes(v) + "/s") } }
                }
            }
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
            .chartLegend(.hidden)
            .frame(height: 80)
            .overlay(alignment: .topLeading) { legend([("Netz ↓", tokens.palette.mint), ("Netz ↑", tokens.palette.cyanLight)]) }
            .accessibilityLabel("Netzverkehr, \(model.historyRange.rawValue)")
        }
    }

    private func legend(_ items: [(String, Color)]) -> some View {
        HStack(spacing: tokens.spacing.s) {
            ForEach(items, id: \.0) { item in
                HStack(spacing: 4) {
                    Circle().fill(item.1).frame(width: 6, height: 6)
                    Text(item.0)
                }
            }
        }
        .font(tokens.typography.meta)
        .foregroundStyle(tokens.palette.textMuted)
        .padding(.leading, 4)
    }

    @ViewBuilder
    private func sectionContent(_ s: MonitorAPI.Summary) -> some View {
        switch model.section {
        case .services:
            let failed = model.services.filter(\.isFailed).count
            Kicker("\(model.services.count) Dienste · \(failed) fehlgeschlagen")
            listCard(model.services) { service in
                row(level: service.isFailed ? .offline : service.isActive ? .online : .unknown,
                    title: service.unit.replacingOccurrences(of: ".service", with: ""),
                    detail: service.description, trailing: service.sub ?? service.active)
            }
        case .containers:
            Kicker("\(model.containers.filter(\.isRunning).count)/\(model.containers.count) Container laufen")
            listCard(model.containers) { container in
                row(level: container.isRunning ? .online : .offline, title: container.name,
                    detail: container.image, trailing: container.status ?? container.state ?? "")
            }
        case .processes:
            Picker("Sortierung", selection: $model.processSort) {
                Text("CPU").tag("cpu")
                Text("RAM").tag("memory")
            }
            .pickerStyle(.segmented)
            .onChange(of: model.processSort) { Task { await model.refreshSection() } }
            listCard(model.processes) { process in
                row(level: nil, title: process.name, detail: "\(process.pid) · \(process.user ?? "?")",
                    trailing: String(format: "%.1f %% · %.1f %%", process.cpuPercent, process.memoryPercent))
            }
        case .network:
            listCard(model.interfaces) { iface in
                row(level: iface.up ? .online : .offline, title: iface.name,
                    detail: (iface.addresses ?? []).joined(separator: ", "),
                    trailing: "↓ \(Self.bytes(iface.rxBytes)) ↑ \(Self.bytes(iface.txBytes))")
            }
        case .disks:
            listCard(s.mounts ?? []) { mount in
                VStack(alignment: .leading, spacing: tokens.spacing.xs) {
                    HStack {
                        Text(mount.mountpoint).font(tokens.typography.caption.weight(.semibold))
                        Spacer()
                        Text("\(Self.bytes(mount.used)) / \(Self.bytes(mount.total))")
                            .font(tokens.typography.meta).monospacedDigit().foregroundStyle(tokens.palette.textMuted)
                    }
                    ProgressView(value: min(max(mount.percent / 100, 0), 1)).tint(color(mount.percent))
                    Text([mount.device, mount.filesystem].compactMap { $0 }.joined(separator: " · "))
                        .font(tokens.typography.meta).foregroundStyle(tokens.palette.textMuted)
                }
            }
        }
    }

    private func listCard<Item: Identifiable, Row: View>(_ items: [Item], @ViewBuilder row: @escaping (Item) -> Row) -> some View {
        SurfaceCard(padding: tokens.spacing.m) {
            if items.isEmpty {
                Text("Keine Daten.").font(tokens.typography.meta).foregroundStyle(tokens.palette.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                LazyVStack(alignment: .leading, spacing: tokens.spacing.s) {
                    ForEach(items) { item in
                        row(item)
                        Divider().opacity(0.3)
                    }
                }
            }
        }
    }

    private func row(level: StatusLevel?, title: String, detail: String?, trailing: String) -> some View {
        HStack(spacing: tokens.spacing.s) {
            if let level { StatusDot(level) }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(tokens.typography.caption).foregroundStyle(tokens.palette.text).lineLimit(1)
                if let detail, !detail.isEmpty {
                    Text(detail).font(tokens.typography.meta).foregroundStyle(tokens.palette.textMuted).lineLimit(1)
                }
            }
            Spacer(minLength: tokens.spacing.s)
            Text(trailing).font(tokens.typography.meta).foregroundStyle(tokens.palette.textSecondary)
                .monospacedDigit().lineLimit(1)
        }
    }

    private func color(_ percent: Double) -> Color {
        percent >= 90 ? tokens.palette.coral : percent >= 70 ? tokens.palette.amber : tokens.palette.mint
    }

    static func bytes(_ value: Double) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(value), countStyle: .binary)
    }

    static func duration(_ seconds: Double) -> String {
        let days = Int(seconds) / 86_400
        let hours = (Int(seconds) % 86_400) / 3_600
        return days > 0 ? "\(days) d \(hours) h" : "\(hours) h \((Int(seconds) % 3_600) / 60) min"
    }
}

/// Nativer Server Monitor statt Web-Oberfläche.
public struct MonitorToolFactory: ToolModuleFactory {
    public let name = "server-monitor"
    public init() {}
    public func canHandle(_ descriptor: ToolDescriptor) -> Bool { descriptor.id == "server-monitor" }
    public func makeModule(for descriptor: ToolDescriptor) -> any ToolModule { MonitorModule(descriptor: descriptor) }
}

struct MonitorModule: ToolModule {
    let descriptor: ToolDescriptor
    @MainActor func makeRootView(context: ToolContext) -> AnyView {
        AnyView(MonitorView(descriptor: descriptor, context: context))
    }
}
#endif
