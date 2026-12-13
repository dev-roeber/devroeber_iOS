import WidgetKit
import SwiftUI
import ActivityKit
import Core
import ToolKit
import DesignSystem

// Widget-Erweiterung (Design Abschnitt 7): Status-Widget für Sperr- und Home-Bildschirm
// und die Live-Aktivität für laufende ytdl-Aufträge.

@main
struct DevroeberWidgets: WidgetBundle {
    init() {
        // Inter Tight und JetBrains Mono liegen im Paket DesignSystem und müssen auch hier registriert werden.
        MainActor.assumeIsolated { SchaltwerkFonts.register() }
    }

    var body: some Widget {
        StatusWidget()
        YtdlLiveActivity()
    }
}

// MARK: - Farben und Schriften „Schaltwerk“

enum Schaltwerk {
    static let ground = Color(red: 0x05 / 255, green: 0x07 / 255, blue: 0x0C / 255)
    static let surface = Color(red: 0x0B / 255, green: 0x12 / 255, blue: 0x20 / 255)
    static let line = Color(red: 0x2A / 255, green: 0x33 / 255, blue: 0x45 / 255)
    static let gold = Color(red: 0xE2 / 255, green: 0xB5 / 255, blue: 0x5A / 255)
    static let cyan = Color(red: 0x67 / 255, green: 0xE8 / 255, blue: 0xF9 / 255)
    static let mint = Color(red: 0x5E / 255, green: 0xEA / 255, blue: 0xD4 / 255)
    static let amber = Color(red: 0xFB / 255, green: 0xBF / 255, blue: 0x24 / 255)
    static let coral = Color(red: 0xFB / 255, green: 0x71 / 255, blue: 0x85 / 255)
    static let text = Color(red: 0xEE / 255, green: 0xF2 / 255, blue: 0xF7 / 255)
    static let muted = Color(red: 0x8A / 255, green: 0x94 / 255, blue: 0xA7 / 255)

    static func kicker(_ size: CGFloat = 11) -> Font { .custom(SchaltwerkFonts.interSemiBold, size: size) }
    static func title(_ size: CGFloat) -> Font { .custom(SchaltwerkFonts.interSemiBold, size: size) }
    static func mono(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom(bold ? SchaltwerkFonts.monoBold : SchaltwerkFonts.monoRegular, size: size)
    }

    static func color(_ level: ToolHealth.Level, stopped: Bool = false) -> Color {
        if stopped { return muted }
        switch level {
        case .online: return mint
        case .degraded: return amber
        case .offline: return coral
        case .unknown: return muted
        }
    }
}

/// Punktraster wie im Design (Platinen-Grund).
struct DotGrid: View {
    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 12
            var y: CGFloat = step / 2
            while y < size.height {
                var x: CGFloat = step / 2
                while x < size.width {
                    context.fill(Path(ellipseIn: CGRect(x: x - 0.6, y: y - 0.6, width: 1.2, height: 1.2)),
                                 with: .color(Schaltwerk.gold.opacity(0.14)))
                    x += step
                }
                y += step
            }
        }
    }
}

// MARK: - Status-Widget

struct StatusEntry: TimelineEntry {
    let date: Date
    let snapshot: StatusSnapshot?
    let error: String?
}

struct StatusProvider: TimelineProvider {
    func placeholder(in context: Context) -> StatusEntry {
        let names = ["Filesharing", "ytdl", "Upscaler", "Diktat", "Dawarich", "Server Monitor", "Windows-VM",
                     "Firefox", "KI-Chat", "n8n", "Shadowbroker", "PhoneBox", "Browser Runner"]
        var snapshot = StatusSnapshot(online: 12, total: 13, problems: ["Upscaler"], date: .now)
        snapshot.tools = names.map { StatusSnapshot.Tool(name: $0, label: $0, level: $0 == "Upscaler" ? .offline : .online) }
        return StatusEntry(date: .now, snapshot: snapshot, error: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (StatusEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
            return
        }
        Task { completion(await Self.load()) }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<StatusEntry>) -> Void) {
        Task {
            let entry = await Self.load()
            // iOS entscheidet selbst, wann neu geladen wird; 15 min sind die Bitte.
            completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(15 * 60))))
        }
    }

    /// Meldet sich mit den Zugangsdaten aus der gemeinsamen Schlüsselbund-Gruppe an und liest `/api/tools/health`.
    static func load() async -> StatusEntry {
        let environment = ServerEnvironment.production
        let api = APIClient(environment: environment,
                            credentials: KeychainCredentialStore(environment: environment,
                                                                 accessGroup: KeychainCredentialStore.sharedAccessGroup))
        do {
            let response = try await api.send(HubAPI.toolHealth)
            return StatusEntry(date: .now, snapshot: StatusSnapshot(health: response.tools), error: nil)
        } catch {
            return StatusEntry(date: .now, snapshot: nil, error: "App öffnen und anmelden")
        }
    }
}

struct StatusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "de.roeber.devroeber.status", provider: StatusProvider()) { entry in
            StatusWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    ZStack {
                        Schaltwerk.ground
                        DotGrid()
                    }
                }
        }
        .configurationDisplayName("Schaltwerk")
        .description("Zustand aller Tools auf devroeber.de.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

/// Ein Tool mit Bauteil-Nummer (J2, U7 …) aus der echten Verdrahtung.
struct BoardPart: Identifiable {
    let id: String
    let part: String
    let label: String
    let color: Color

    static func parts(from snapshot: StatusSnapshot?) -> [BoardPart] {
        guard let snapshot else { return [] }
        return snapshot.tools.map { tool in
            let part = ToolCatalog.entry(forName: tool.name).flatMap { ToolWiring.byToolID[$0.id] }?.part ?? "U?"
            return BoardPart(id: tool.name, part: part, label: tool.label,
                             color: Schaltwerk.color(tool.level, stopped: tool.stopped))
        }
        .sorted { sortKey($0.part) < sortKey($1.part) }
    }

    /// J vor U, dann nach Nummer.
    private static func sortKey(_ part: String) -> (Int, Int) {
        (part.hasPrefix("J") ? 0 : 1, Int(part.dropFirst()) ?? 99)
    }
}

struct StatusWidgetView: View {
    let entry: StatusEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryInline:
            Text(inlineText)
        case .accessoryCircular:
            Gauge(value: Double(entry.snapshot?.online ?? 0), in: 0...Double(max(entry.snapshot?.total ?? 1, 1))) {
                Text("devroeber")
            } currentValueLabel: {
                Text(entry.snapshot.map { "\($0.online)" } ?? "–").font(Schaltwerk.mono(15, bold: true))
            }
            .gaugeStyle(.accessoryCircularCapacity)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("SCHALTWERK").font(Schaltwerk.kicker(10)).tracking(1)
                Text(entry.snapshot?.headline ?? "keine Daten").font(Schaltwerk.title(15))
                Text(countText).font(Schaltwerk.mono(12))
            }
        case .systemMedium:
            HStack(spacing: 12) {
                BoardView(parts: BoardPart.parts(from: entry.snapshot))
                summary
            }
        default:
            smallView
        }
    }

    // Klein: Ring mit aktiven Tools, Kopfzeile, gestörte Bauteile.
    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("SCHALTWERK").font(Schaltwerk.kicker(10)).tracking(1.2).foregroundStyle(Schaltwerk.gold)
            HStack(spacing: 10) {
                ZStack {
                    Circle().stroke(Schaltwerk.line, lineWidth: 4)
                    Circle()
                        .trim(from: 0, to: fraction)
                        .stroke(stateColor, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(entry.snapshot.map { "\($0.online)" } ?? "–")
                        .font(Schaltwerk.mono(18, bold: true))
                        .foregroundStyle(Schaltwerk.text)
                }
                .frame(width: 52, height: 52)
                Text(entry.snapshot.map { "von \($0.total)\naktiv" } ?? "")
                    .font(Schaltwerk.mono(11))
                    .foregroundStyle(Schaltwerk.muted)
            }
            Spacer(minLength: 0)
            Text(entry.snapshot?.headline ?? "keine Daten")
                .font(Schaltwerk.title(16))
                .foregroundStyle(Schaltwerk.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            footer(maxProblems: 1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // Mittel, rechte Hälfte: wie Design 7.1.
    private var summary: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("SCHALTWERK").font(Schaltwerk.kicker(10)).tracking(1.2).foregroundStyle(Schaltwerk.gold)
            Spacer(minLength: 0)
            Text(entry.snapshot?.headline ?? "keine Daten")
                .font(Schaltwerk.title(20))
                .foregroundStyle(Schaltwerk.text)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(countText)
                .font(Schaltwerk.mono(12, bold: true))
                .foregroundStyle(stateColor)
            Spacer(minLength: 0)
            footer(maxProblems: 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func footer(maxProblems: Int) -> some View {
        let problems = problemParts
        if !problems.isEmpty {
            ForEach(problems.prefix(maxProblems)) { part in
                Text("\(part.part) \(part.label)")
                    .font(Schaltwerk.mono(10))
                    .foregroundStyle(part.color)
                    .lineLimit(1)
            }
        } else if let error = entry.error {
            Text(error).font(Schaltwerk.mono(10)).foregroundStyle(Schaltwerk.muted).lineLimit(2)
        }
        Text(entry.date, style: .time)
            .font(Schaltwerk.mono(10))
            .foregroundStyle(Schaltwerk.muted)
    }

    private var problemParts: [BoardPart] {
        let problems = Set(entry.snapshot?.problems ?? [])
        return BoardPart.parts(from: entry.snapshot).filter { problems.contains($0.label) }
    }

    private var fraction: CGFloat {
        guard let snapshot = entry.snapshot, snapshot.total > 0 else { return 0 }
        return CGFloat(snapshot.online) / CGFloat(snapshot.total)
    }

    private var countText: String {
        guard let snapshot = entry.snapshot, snapshot.total > 0 else { return "–" }
        return "\(snapshot.online)/\(snapshot.total) aktiv"
    }

    private var inlineText: String {
        guard let snapshot = entry.snapshot, snapshot.total > 0 else { return "devroeber · keine Daten" }
        return "devroeber \(snapshot.online)/\(snapshot.total) · \(snapshot.headline)"
    }

    private var stateColor: Color {
        guard let snapshot = entry.snapshot, snapshot.total > 0 else { return Schaltwerk.muted }
        return snapshot.problems.isEmpty ? Schaltwerk.mint : Schaltwerk.amber
    }
}

/// Mini-Platine: Bauteile oben und unten an einer goldenen Sammelleitung, LED je Tool im Zustand.
struct BoardView: View {
    let parts: [BoardPart]

    var body: some View {
        let half = (parts.count + 1) / 2
        let top = Array(parts.prefix(half))
        let bottom = Array(parts.dropFirst(half))
        VStack(spacing: 0) {
            row(top, above: true)
            HStack(spacing: 3) {
                Text("J1").font(Schaltwerk.mono(8, bold: true)).foregroundStyle(Schaltwerk.gold)
                Rectangle().fill(Schaltwerk.gold.opacity(0.8)).frame(height: 1.5)
                Circle().stroke(Schaltwerk.gold, lineWidth: 1).frame(width: 4, height: 4)
            }
            row(bottom, above: false)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Schaltwerk.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Schaltwerk.gold.opacity(0.35), lineWidth: 0.75))
    }

    private func row(_ items: [BoardPart], above: Bool) -> some View {
        HStack(alignment: above ? .bottom : .top, spacing: 2) {
            ForEach(items) { part in
                VStack(spacing: 1) {
                    if above { chip(part); trace } else { trace; chip(part) }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxHeight: .infinity, alignment: above ? .bottom : .top)
        .padding(.leading, 14)
    }

    private var trace: some View {
        Rectangle().fill(Schaltwerk.gold.opacity(0.6)).frame(width: 1, height: 8)
    }

    private func chip(_ part: BoardPart) -> some View {
        VStack(spacing: 2) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Schaltwerk.ground)
                .overlay(RoundedRectangle(cornerRadius: 2).stroke(Schaltwerk.line, lineWidth: 1))
                .overlay(Circle().fill(part.color).frame(width: 5, height: 5).shadow(color: part.color, radius: 2))
                .frame(width: 16, height: 13)
            Text(part.part)
                .font(Schaltwerk.mono(7))
                .foregroundStyle(Schaltwerk.muted)
                .fixedSize()
        }
    }
}

// MARK: - Live-Aktivität ytdl

struct YtdlLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: YtdlActivityAttributes.self) { context in
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("YTDL · J2").font(.caption2.weight(.semibold)).tracking(1).foregroundStyle(Schaltwerk.gold)
                    Text(context.state.title).font(.headline).foregroundStyle(.white).lineLimit(1)
                    Text(detail(context.state)).font(Schaltwerk.mono(12)).foregroundStyle(Schaltwerk.muted)
                }
                Spacer()
                Text(percentText(context.state))
                    .font(.system(.title, design: .monospaced).weight(.bold))
                    .foregroundStyle(context.state.finished ? Schaltwerk.mint : Schaltwerk.cyan)
            }
            .padding()
            .activityBackgroundTint(Schaltwerk.ground)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text("ytdl").font(.caption.weight(.semibold)).foregroundStyle(Schaltwerk.gold)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(percentText(context.state)).font(Schaltwerk.mono(12)).foregroundStyle(Schaltwerk.cyan)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(context.state.title).font(.subheadline).lineLimit(1)
                        if let percent = context.state.percent {
                            ProgressView(value: min(max(percent / 100, 0), 1)).tint(Schaltwerk.cyan)
                        }
                        Text(detail(context.state)).font(Schaltwerk.mono(11)).foregroundStyle(Schaltwerk.muted)
                    }
                }
            } compactLeading: {
                Image(systemName: "arrow.down.circle").foregroundStyle(Schaltwerk.cyan)
            } compactTrailing: {
                Text(percentText(context.state)).font(Schaltwerk.mono(11))
            } minimal: {
                Image(systemName: context.state.finished ? "checkmark.circle" : "arrow.down.circle")
                    .foregroundStyle(context.state.finished ? Schaltwerk.mint : Schaltwerk.cyan)
            }
        }
    }

    private func percentText(_ state: YtdlActivityAttributes.ContentState) -> String {
        if state.finished { return "fertig" }
        return state.percent.map { "\(Int($0)) %" } ?? "…"
    }

    private func detail(_ state: YtdlActivityAttributes.ContentState) -> String {
        [state.speed, state.eta.map { "ETA \($0)" }].compactMap { $0 }.joined(separator: " · ")
    }
}
