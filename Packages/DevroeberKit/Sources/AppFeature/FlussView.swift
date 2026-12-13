import SwiftUI
import Core
import ToolKit
import DesignSystem
import ToolChrome
import WebTools

/// Tab 2.3 „Fluss“: der Weg vom iPhone über Caddy und Anmeldung zu den Diensten.
/// Durchsatz (req/s) und Verlauf liefert der Server noch nicht, sie stehen als „keine Daten“ da.
struct FlussView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.designTokens) private var tokens

    var body: some View {
        SchaltwerkPage(title: "Fluss") {
            PageHeader(kicker: "Fluss · Pipeline", title: "Signalfluss", subtitle: "Durchsatz: keine Daten")
            SurfaceCard {
                VStack(alignment: .leading, spacing: 0) {
                    stage(part: "iPhone", title: "Gerät", detail: model.isOffline ? "offline" : "verbunden", zone: .device)
                    connector
                    stage(part: "J1", title: "caddy-pub :443", detail: "\(count(.public)) öffentliche Tools", zone: .public)
                    connector
                    stage(part: "TS0", title: "Tailnet devroeber", detail: "\(count(.tailnet)) Tailnet-Tools", zone: .tailnet)
                    connector
                    stage(part: "U3", title: "forward_auth :8098", detail: "\(authCount) Tools hinter Anmeldung", zone: .internal, auth: true)
                    connector
                    stage(part: "Dienste", title: "\(model.tools.count) Einschübe", detail: "\(model.count(.online)) laufen", zone: .internal)
                }
            }
            VStack(alignment: .leading, spacing: tokens.spacing.s) {
                Kicker("Verlauf 24 h")
                SurfaceCard(padding: tokens.spacing.m) {
                    VStack(alignment: .leading, spacing: tokens.spacing.s) {
                        HeatmapStrip.noData
                        Text("keine Daten · der Server speichert noch keinen Verlauf")
                            .font(tokens.typography.meta)
                            .foregroundStyle(tokens.palette.textMuted)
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
