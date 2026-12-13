import SwiftUI
import Core
import ToolKit
import DesignSystem
import ToolChrome

// Abschnitt 3 „Netz und Betrieb“: Schaltplan mit Inspektor (3.1/8.2) und Topologie in Zonen (3.3/8.4).
// Alle Angaben stammen aus der Verdrahtung (`ToolWiring`, geprüft gegen das Caddyfile) und `/api/tools/health`.
// Durchsatz je Netz liefert der Server nicht; die Ansichten zeigen dafür nichts an.

/// Schaltplan: ein Netz je Tool-Route, gruppiert nach Eingang (öffentlich über J1 oder Tailnet).
/// Hochformat: Liste, darunter der Inspektor des gewählten Netzes. Querformat: Liste links, Inspektor rechts.
struct SchaltplanView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.designTokens) private var tokens
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var selectedID: String?

    private var nets: [ToolDescriptor] { model.tools.filter { $0.wiring != nil } }
    private var selected: ToolDescriptor? { nets.first { $0.id == selectedID } ?? nets.first }

    var body: some View {
        Group {
            if verticalSizeClass == .compact {
                HStack(alignment: .top, spacing: tokens.spacing.l) {
                    ScrollView { netList.padding(.bottom, tokens.spacing.xxl) }
                    ScrollView { inspector.padding(.bottom, tokens.spacing.xxl) }
                        .frame(width: 340)
                }
                .padding(.horizontal, tokens.spacing.pageLandscape)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: tokens.spacing.l) {
                        inspector
                        netList
                    }
                    .padding(.horizontal, tokens.spacing.page)
                    .padding(.bottom, tokens.spacing.xxl)
                }
            }
        }
        .background(SchaltwerkBackground().ignoresSafeArea())
        .navigationTitle("Schaltplan")
        .toolbarTitleDisplayMode(.inline)
    }

    private var netList: some View {
        VStack(alignment: .leading, spacing: tokens.spacing.m) {
            PageHeader(kicker: "Schaltplan · Netze", title: "\(nets.count) Netze",
                       subtitle: "Quelle: Caddyfile · Zustand live")
            group("Öffentlich über J1 :443", nets.filter { !isTailnetEntry($0) })
            group("Über das Tailnet", nets.filter(isTailnetEntry))
        }
    }

    @ViewBuilder
    private func group(_ title: String, _ items: [ToolDescriptor]) -> some View {
        if !items.isEmpty {
            Kicker(title)
            SurfaceCard(padding: tokens.spacing.s) {
                VStack(spacing: 0) {
                    ForEach(items) { tool in
                        Button { selectedID = tool.id } label: { netRow(tool) }
                            .buttonStyle(.plain)
                        if tool.id != items.last?.id { Divider().overlay(tokens.palette.surfaceLine) }
                    }
                }
            }
        }
    }

    private func netRow(_ tool: ToolDescriptor) -> some View {
        HStack(spacing: tokens.spacing.s) {
            PartTag(tool.part)
            VStack(alignment: .leading, spacing: 0) {
                Text(tool.title).font(tokens.typography.rowTitle).foregroundStyle(tokens.palette.text)
                Text(tool.wiring?.route ?? "").font(tokens.typography.meta).foregroundStyle(tokens.palette.textMuted)
                    .lineLimit(1)
            }
            Spacer()
            StatusDot(model.statusLevel(for: tool))
        }
        .padding(.vertical, tokens.spacing.s)
        .padding(.horizontal, tokens.spacing.xs)
        .background(selected?.id == tool.id ? tokens.palette.cyan.opacity(0.08) : .clear,
                    in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .accessibilityAddTraits(selected?.id == tool.id ? .isSelected : [])
    }

    /// Inspektor wie Design 3.1 unten bzw. 8.2 rechts: gewähltes Netz, Antwortzeit, Hops, Weg, Dienst öffnen.
    @ViewBuilder
    private var inspector: some View {
        if let tool = selected, let wiring = tool.wiring {
            let health = model.health(for: tool)
            SurfaceCard {
                VStack(alignment: .leading, spacing: tokens.spacing.m) {
                    HStack(alignment: .firstTextBaseline) {
                        Kicker("Netz gewählt")
                        Spacer()
                        Text(metaLine(health: health, hops: wiring.path.count))
                            .font(tokens.typography.meta)
                            .foregroundStyle(tokens.palette.cyan)
                    }
                    Text(tool.title).font(tokens.typography.pageTitle).foregroundStyle(tokens.palette.text)
                    Text(wiring.route).font(tokens.typography.meta).foregroundStyle(tokens.palette.textMuted)
                    SignalPathView(hops: wiring.path, active: model.statusLevel(for: tool) == .online)
                    ToolLink(tool: tool) {
                        Text("Dienst öffnen")
                            .font(tokens.typography.rowTitle)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, tokens.spacing.s)
                    }
                    .buttonStyle(.glassProminent)
                }
            }
        } else {
            SurfaceCard {
                Text("Keine Netze bekannt.").font(tokens.typography.body).foregroundStyle(tokens.palette.textMuted)
            }
        }
    }

    private func metaLine(health: ToolHealth?, hops: Int) -> String {
        let latency = health?.latencyMs.map { "\(Int($0.rounded())) ms" } ?? "– ms"
        return "\(latency) · \(hops) Hops"
    }

    private func isTailnetEntry(_ tool: ToolDescriptor) -> Bool {
        tool.wiring?.path.dropFirst().first?.zone == .tailnet
    }
}

/// Topologie: Zonen Internet, Public Edge, Tailnet, Server intern; Ports mit Zustands-LED.
/// Hochformat: Zonen untereinander. Querformat: Zonen als Spalten (Design 8.4).
struct TopologieView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.designTokens) private var tokens
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private struct Node: Identifiable {
        let id: String
        let title: String
        let detail: String
        var level: StatusLevel?
    }

    var body: some View {
        ScrollView(verticalSizeClass == .compact ? [.vertical, .horizontal] : .vertical) {
            VStack(alignment: .leading, spacing: tokens.spacing.l) {
                PageHeader(kicker: "Netzplan · Zonen", title: "Topologie",
                           subtitle: "4 Zonen · \(internalNodes.count + tailnetNodes.count) Ports aus der Verdrahtung")
                if verticalSizeClass == .compact {
                    HStack(alignment: .top, spacing: tokens.spacing.m) { zones }
                } else {
                    VStack(alignment: .leading, spacing: tokens.spacing.m) { zones }
                }
                Text("Belegung laut Caddyfile und Verdrahtungstabelle der App. Zustand aus /api/tools/health.")
                    .font(tokens.typography.meta)
                    .foregroundStyle(tokens.palette.textMuted)
            }
            .padding(.horizontal, verticalSizeClass == .compact ? tokens.spacing.pageLandscape : tokens.spacing.page)
            .padding(.bottom, tokens.spacing.xxl)
        }
        .background(SchaltwerkBackground().ignoresSafeArea())
        .navigationTitle("Topologie")
        .toolbarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var zones: some View {
        zone("Internet", subtitle: "öffentlich", color: tokens.palette.signalRed, nodes: [
            Node(id: "clients", title: "Clients", detail: "beliebig"),
            Node(id: "iphone", title: "iPhone", detail: model.isOffline ? "offline" : "über devroeber.de"),
        ])
        zone("Public Edge", subtitle: ":443", color: tokens.palette.gold, nodes: [
            Node(id: "caddy-pub", title: "caddy-pub", detail: "J1 :443 → caddy :8090"),
            Node(id: "auth", title: "forward_auth", detail: "U3 dashboard :8098"),
        ])
        zone("Tailnet", subtitle: "tailscale0", color: tokens.palette.cyan, nodes: [
            Node(id: "ts0", title: "devroeber", detail: "100.113.100.41 · Serve-Host"),
            Node(id: "pc", title: "pc-wohnzimmer", detail: ".58 · RTX 3070 Ti"),
        ] + tailnetNodes)
        zone("Server intern", subtitle: "127.0.0.1", color: tokens.palette.mint, nodes: internalNodes)
    }

    /// Dienste, deren letzter Hop im Tailnet liegt (z. B. ytdl :8099, Windows-VM :8006).
    private var tailnetNodes: [Node] { nodes(where: { $0 == .tailnet }) }
    private var internalNodes: [Node] { nodes(where: { $0 == .internal }) }

    private func nodes(where match: (ToolZone) -> Bool) -> [Node] {
        model.tools.compactMap { tool in
            guard let wiring = tool.wiring, let last = wiring.path.last, match(last.zone) else { return nil }
            return Node(id: tool.id, title: wiring.port, detail: "\(wiring.part) \(tool.title)",
                        level: model.statusLevel(for: tool))
        }
    }

    private func zone(_ title: String, subtitle: String, color: Color, nodes: [Node]) -> some View {
        VStack(alignment: .leading, spacing: tokens.spacing.s) {
            HStack {
                Text(title.uppercased()).font(tokens.typography.kicker).tracking(1).foregroundStyle(color)
                Spacer()
                Text(subtitle).font(tokens.typography.meta).foregroundStyle(tokens.palette.textMuted)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: tokens.spacing.s)],
                      alignment: .leading, spacing: tokens.spacing.s) {
                ForEach(nodes) { node in
                    HStack(alignment: .top, spacing: tokens.spacing.xs) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(node.title).font(tokens.typography.metric).foregroundStyle(tokens.palette.text)
                            Text(node.detail).font(tokens.typography.meta).foregroundStyle(tokens.palette.textMuted)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 0)
                        if let level = node.level { StatusDot(level) }
                    }
                    .padding(tokens.spacing.s)
                    .background(tokens.palette.groundDeep, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(tokens.palette.surfaceLine, lineWidth: 1))
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(tokens.spacing.m)
        .frame(width: verticalSizeClass == .compact ? 260 : nil, alignment: .topLeading)
        .frame(maxWidth: verticalSizeClass == .compact ? nil : .infinity, alignment: .topLeading)
        .background(tokens.palette.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(color.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
    }
}
