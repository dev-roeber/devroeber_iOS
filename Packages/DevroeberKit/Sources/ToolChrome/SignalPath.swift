import SwiftUI
import ToolKit
import DesignSystem

public extension Zone {
    init(_ zone: ToolZone) {
        switch zone {
        case .device: self = .device
        case .public: self = .public
        case .tailnet: self = .tailnet
        case .internal: self = .internal
        }
    }
}

/// Signalweg mit Zonenband: Chips auf goldener Bahn, Auth-Abschnitte rot, Ziel cyan.
public struct SignalPathView: View {
    @Environment(\.designTokens) private var tokens
    let hops: [SignalHop]
    var active: Bool

    public init(hops: [SignalHop], active: Bool = false) {
        self.hops = hops
        self.active = active
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: tokens.spacing.xs) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(Array(hops.enumerated()), id: \.offset) { index, hop in
                        if index > 0 {
                            Rectangle()
                                .fill(tokens.palette.gold.opacity(active ? 0.9 : 0.4))
                                .frame(width: 12, height: 1.5)
                        }
                        Text(hop.label)
                            .font(tokens.typography.meta.weight(index == hops.count - 1 ? .bold : .regular))
                            .foregroundStyle(color(for: hop, last: index == hops.count - 1))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .overlay(
                                RoundedRectangle(cornerRadius: tokens.radius.chip, style: .continuous)
                                    .strokeBorder(color(for: hop, last: index == hops.count - 1).opacity(0.5), lineWidth: 0.5)
                            )
                    }
                }
            }
            HStack(spacing: 2) {
                ForEach(Array(hops.enumerated()), id: \.offset) { _, hop in
                    Zone(hop.zone).color(tokens.palette)
                        .frame(height: 3)
                        .clipShape(Capsule())
                }
            }
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Signalweg: " + hops.map(\.label).joined(separator: ", "))
    }

    private func color(for hop: SignalHop, last: Bool) -> Color {
        if hop.isAuth { return tokens.palette.signalRed }
        if last { return tokens.palette.cyan }
        return tokens.palette.textSecondary
    }
}

/// Tool-Seite (Design Abschnitt 5): Bauteil, Port, Signalweg mit Zonenband und Verlauf.
/// Erreichbar über den Info-Knopf jedes Web-Moduls.
public struct ToolInfoSheet: View {
    @Environment(\.designTokens) private var tokens
    @Environment(\.dismiss) private var dismiss
    let descriptor: ToolDescriptor

    public init(descriptor: ToolDescriptor) {
        self.descriptor = descriptor
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: tokens.spacing.l) {
                    PageHeader(kicker: "\(descriptor.part) · \(descriptor.group.rawValue)",
                               title: descriptor.title,
                               subtitle: descriptor.adminOnly ? "nur Admin" : descriptor.displayAddress)
                    SurfaceCard {
                        VStack(alignment: .leading, spacing: tokens.spacing.m) {
                            Kicker("Signalweg")
                            if let path = descriptor.wiring?.path {
                                SignalPathView(hops: path, active: true)
                                HStack(spacing: tokens.spacing.s) {
                                    ForEach(Zone.allCases, id: \.self) { zone in
                                        if path.contains(where: { Zone($0.zone) == zone }) { ZoneTag(zone) }
                                    }
                                }
                            } else {
                                Text("keine Daten · Verdrahtung für dieses Tool ist nicht hinterlegt")
                                    .font(tokens.typography.meta)
                                    .foregroundStyle(tokens.palette.textMuted)
                            }
                        }
                    }
                    SurfaceCard {
                        VStack(alignment: .leading, spacing: tokens.spacing.m) {
                            HStack(alignment: .top) {
                                Metric(descriptor.wiring?.port ?? "–", label: "Port")
                                Spacer()
                                Metric(descriptor.scope == .tailnet ? "Tailnet" : "Public", label: "Zugang",
                                       color: Zone(descriptor.scope == .tailnet ? .tailnet : .public).color(tokens.palette))
                                Spacer()
                                Metric(descriptor.vendor ?? "devroeber", label: "Anbieter")
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: tokens.spacing.s) {
                        Kicker("Telemetrie 24 h")
                        SurfaceCard(padding: tokens.spacing.m) {
                            VStack(alignment: .leading, spacing: tokens.spacing.s) {
                                HeatmapStrip.noData
                                Text("keine Daten · der Server liefert noch keinen Verlauf je Tool")
                                    .font(tokens.typography.meta)
                                    .foregroundStyle(tokens.palette.textMuted)
                            }
                        }
                    }
                }
                .padding(tokens.spacing.page)
            }
            .background(SchaltwerkBackground().ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fertig", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
