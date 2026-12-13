import SwiftUI
import Core
import ToolKit
import DesignSystem
import ToolChrome
import WebTools

/// Tab 2.3 „Fluss“: der Weg vom iPhone über Caddy und Anmeldung zu den Diensten.
/// Durchsatz = Anmeldeprüfungen (forward_auth) laut `/api/tools/health` → `traffic`; das Lastbild misst die App selbst.
/// Im Querformat läuft die Pipeline waagerecht (Design 8.3).
struct FlussView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.designTokens) private var tokens
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private struct Stage {
        let part: String
        let title: String
        let detail: String
        let zone: Zone
        var auth = false
    }

    private var stages: [Stage] {
        [
            Stage(part: "iPhone", title: "Gerät", detail: model.isOffline ? "offline" : "verbunden", zone: .device),
            Stage(part: "J1", title: "caddy-pub :443", detail: "\(count(.public)) öffentliche Tools", zone: .public),
            Stage(part: "TS0", title: "Tailnet devroeber", detail: "\(count(.tailnet)) Tailnet-Tools", zone: .tailnet),
            Stage(part: "U3", title: "forward_auth :8098", detail: authDetail, zone: .internal, auth: true),
            Stage(part: "Dienste", title: "\(model.tools.count) Einschübe", detail: "\(model.count(.online)) laufen", zone: .internal),
        ]
    }

    private var throughputLine: String {
        guard let traffic = model.traffic else { return "Durchsatz: keine Daten" }
        return "Anmeldeprüfungen: \(traffic.rateLabel)"
    }

    private var authDetail: String {
        guard let traffic = model.traffic else { return "\(authCount) Tools hinter Anmeldung" }
        return "\(authCount) Tools · \(traffic.allowed) ok · \(traffic.redirected) Login · \(traffic.denied) abgewiesen"
    }

    var body: some View {
        SchaltwerkPage(title: "Fluss") {
            PageHeader(kicker: "Fluss · Pipeline", title: "Signalfluss", subtitle: throughputLine)
            HStack(spacing: tokens.spacing.s) {
                NavigationLink { SchaltplanView() } label: {
                    Label("Schaltplan", systemImage: "point.3.filled.connected.trianglepath.dotted")
                        .frame(maxWidth: .infinity)
                }
                NavigationLink { TopologieView() } label: {
                    Label("Topologie", systemImage: "square.grid.3x3.topleft.filled")
                        .frame(maxWidth: .infinity)
                }
            }
            .font(tokens.typography.rowTitle)
            .buttonStyle(.glass)
            .controlSize(.large)
            SurfaceCard {
                if verticalSizeClass == .compact {
                    // Querformat 8.3: Pipeline waagerecht.
                    HStack(alignment: .center, spacing: 0) {
                        ForEach(Array(stages.enumerated()), id: \.offset) { index, item in
                            if index > 0 { horizontalConnector }
                            stageCard(item)
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(stages.enumerated()), id: \.offset) { index, item in
                            if index > 0 { connector }
                            stage(part: item.part, title: item.title, detail: item.detail, zone: item.zone, auth: item.auth)
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: tokens.spacing.s) {
                HStack {
                    Kicker("Lastbild · 24 h")
                    Spacer()
                    Text("30-min-Felder · von der App gemessen")
                        .font(tokens.typography.meta)
                        .foregroundStyle(tokens.palette.textMuted)
                }
                SurfaceCard(padding: tokens.spacing.m) {
                    VStack(alignment: .leading, spacing: tokens.spacing.xs) {
                        ForEach(model.tools) { tool in
                            HStack(spacing: tokens.spacing.s) {
                                Text(tool.part)
                                    .font(tokens.typography.meta)
                                    .foregroundStyle(tokens.palette.textMuted)
                                    .frame(width: 34, alignment: .leading)
                                Text(tool.title)
                                    .font(tokens.typography.caption)
                                    .foregroundStyle(tokens.palette.text)
                                    .lineLimit(1)
                                    .frame(width: verticalSizeClass == .compact ? 130 : 84, alignment: .leading)
                                HeatmapStrip(values: model.telemetry.series(for: tool.healthName).heat(now: Date()))
                            }
                            .accessibilityElement(children: .combine)
                        }
                        Text("Leere Felder: keine Messung (App war geschlossen). Der Server führt keinen Verlauf.")
                            .font(tokens.typography.meta)
                            .foregroundStyle(tokens.palette.textMuted)
                            .padding(.top, tokens.spacing.xs)
                    }
                }
            }
            VStack(alignment: .leading, spacing: tokens.spacing.s) {
                Kicker("Wege je Tool")
                ForEach(model.tools.filter { $0.wiring != nil }) { tool in
                    ToolLink(tool: tool) {
                        SurfaceCard(padding: tokens.spacing.m) {
                            VStack(alignment: .leading, spacing: tokens.spacing.s) {
                                HStack {
                                    PartTag(tool.part)
                                    Text(tool.title).font(tokens.typography.rowTitle).foregroundStyle(tokens.palette.text)
                                    Spacer()
                                    StatusDot(model.statusLevel(for: tool))
                                }
                                if let path = tool.wiring?.path {
                                    SignalPathView(hops: path, active: model.statusLevel(for: tool) == .online)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func count(_ scope: ToolScope) -> Int { model.tools.filter { $0.scope == scope }.count }

    private var authCount: Int {
        model.tools.filter { $0.wiring?.path.contains(where: \.isAuth) ?? false }.count
    }

    private var connector: some View {
        Rectangle()
            .fill(tokens.palette.gold.opacity(0.6))
            .frame(width: 1.5, height: 18)
            .padding(.leading, 21)
    }

    private var horizontalConnector: some View {
        Rectangle()
            .fill(tokens.palette.gold.opacity(0.6))
            .frame(minWidth: 8, maxWidth: 24, maxHeight: 1.5)
    }

    private func stageCard(_ item: Stage) -> some View {
        VStack(alignment: .leading, spacing: tokens.spacing.xs) {
            HStack(spacing: tokens.spacing.xs) {
                PartTag(item.part)
                Spacer(minLength: 0)
            }
            Text(item.title)
                .font(tokens.typography.rowTitle)
                .foregroundStyle(item.auth ? tokens.palette.signalRed : tokens.palette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(item.detail)
                .font(tokens.typography.meta)
                .foregroundStyle(tokens.palette.textMuted)
                .lineLimit(2)
            ZoneTag(item.zone)
        }
        .padding(tokens.spacing.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(tokens.palette.surfaceLine, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private func stage(part: String, title: String, detail: String, zone: Zone, auth: Bool = false) -> some View {
        HStack(spacing: tokens.spacing.m) {
            PartTag(part)
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(tokens.typography.rowTitle)
                    .foregroundStyle(auth ? tokens.palette.signalRed : tokens.palette.text)
                Text(detail)
                    .font(tokens.typography.meta)
                    .foregroundStyle(tokens.palette.textMuted)
            }
            Spacer()
            ZoneTag(zone)
        }
        .accessibilityElement(children: .combine)
    }
}
