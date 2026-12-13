import WidgetKit
import SwiftUI
import ActivityKit
import Core

// Widget-Erweiterung (Design Abschnitt 7): Status-Widget für Sperr- und Home-Bildschirm
// und die Live-Aktivität für laufende ytdl-Aufträge.

@main
struct DevroeberWidgets: WidgetBundle {
    var body: some Widget {
        StatusWidget()
        YtdlLiveActivity()
    }
}

// MARK: - Farben „Schaltwerk“ (ohne DesignSystem-Paket, damit die Erweiterung klein bleibt)

enum Schaltwerk {
    static let ground = Color(red: 0x05 / 255, green: 0x07 / 255, blue: 0x0C / 255)
    static let gold = Color(red: 0xE2 / 255, green: 0xB5 / 255, blue: 0x5A / 255)
    static let cyan = Color(red: 0x67 / 255, green: 0xE8 / 255, blue: 0xF9 / 255)
    static let mint = Color(red: 0x5E / 255, green: 0xEA / 255, blue: 0xD4 / 255)
    static let amber = Color(red: 0xFB / 255, green: 0xBF / 255, blue: 0x24 / 255)
    static let coral = Color(red: 0xFB / 255, green: 0x71 / 255, blue: 0x85 / 255)
    static let muted = Color(red: 0x8A / 255, green: 0x94 / 255, blue: 0xA7 / 255)
}

// MARK: - Status-Widget

struct StatusEntry: TimelineEntry {
    let date: Date
    let snapshot: StatusSnapshot?
    let error: String?
}

struct StatusProvider: TimelineProvider {
    func placeholder(in context: Context) -> StatusEntry {
        StatusEntry(date: .now, snapshot: StatusSnapshot(online: 11, total: 13, problems: ["Upscaler"], date: .now), error: nil)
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
                .containerBackground(Schaltwerk.ground, for: .widget)
        }
        .configurationDisplayName("Schaltwerk")
        .description("Zustand aller Tools auf devroeber.de.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct StatusWidgetView: View {
    let entry: StatusEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryInline:
            Text(inlineText)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("SCHALTWERK").font(.caption2.weight(.semibold))
                Text(entry.snapshot?.headline ?? "keine Daten").font(.headline)
                Text(countText).font(.caption.monospacedDigit())
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                Text("SCHALTWERK")
                    .font(.caption2.weight(.semibold))
                    .tracking(1)
                    .foregroundStyle(Schaltwerk.gold)
                Text(entry.snapshot?.headline ?? "keine Daten")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(countText)
                    .font(.system(.title2, design: .monospaced).weight(.bold))
                    .foregroundStyle(stateColor)
                    .contentTransition(.numericText())
                Spacer(minLength: 0)
                if let problems = entry.snapshot?.problems, !problems.isEmpty {
                    Text(problems.prefix(family == .systemMedium ? 4 : 2).joined(separator: " · "))
                        .font(.caption2)
                        .foregroundStyle(Schaltwerk.amber)
                        .lineLimit(2)
                } else if let error = entry.error {
                    Text(error).font(.caption2).foregroundStyle(Schaltwerk.muted)
                }
                Text(entry.date, style: .time)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(Schaltwerk.muted)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var countText: String {
        guard let snapshot = entry.snapshot, snapshot.total > 0 else { return "–" }
        return "\(snapshot.online)/\(snapshot.total) aktiv"
    }

    private var inlineText: String {
        guard let snapshot = entry.snapshot, snapshot.total > 0 else { return "devroeber · keine Daten" }
        return "devroeber \(snapshot.online)/\(snapshot.total)"
    }

    private var stateColor: Color {
        guard let snapshot = entry.snapshot, snapshot.total > 0 else { return Schaltwerk.muted }
        return snapshot.problems.isEmpty ? Schaltwerk.mint : Schaltwerk.amber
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
                    Text(detail(context.state)).font(.caption.monospacedDigit()).foregroundStyle(Schaltwerk.muted)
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
                    Text(percentText(context.state)).font(.caption.monospacedDigit()).foregroundStyle(Schaltwerk.cyan)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(context.state.title).font(.subheadline).lineLimit(1)
                        if let percent = context.state.percent {
                            ProgressView(value: min(max(percent / 100, 0), 1)).tint(Schaltwerk.cyan)
                        }
                        Text(detail(context.state)).font(.caption2.monospacedDigit()).foregroundStyle(Schaltwerk.muted)
                    }
                }
            } compactLeading: {
                Image(systemName: "arrow.down.circle").foregroundStyle(Schaltwerk.cyan)
            } compactTrailing: {
                Text(percentText(context.state)).font(.caption2.monospacedDigit())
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
