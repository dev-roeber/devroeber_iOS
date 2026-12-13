import SwiftUI
import Core
import ToolKit
import DesignSystem

/// Tab 2.1 „Schaltwerk“: Gesamtzustand und Platine mit allen Einschüben am Bus.
struct SchaltwerkView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.designTokens) private var tokens

    var body: some View {
        SchaltwerkPage(title: "Schaltwerk") {
            PageHeader(kicker: "Schaltwerk · \(model.environment.host)", title: headline, subtitle: summary)
            if model.isInitialLoad {
                SkeletonRows(count: 4)
            } else if model.tools.isEmpty {
                EmptyToolsCard()
            } else {
                SurfaceCard(padding: tokens.spacing.m) {
                    BoardView(tools: model.tools)
                }
                StatusSummaryCard()
            }
        }
    }

    private var headline: String {
        if model.isOffline || model.healthByName.isEmpty { return "Stand unbekannt" }
        if model.count(.offline) > 0 { return "Störung" }
        if model.count(.degraded) > 0 { return "Teilweise wartend" }
        return "Alles im Fluss"
    }

    private var summary: String {
        "\(model.count(.online))/\(model.tools.count) aktiv"
    }
}

/// Platine: senkrechter Bus (devroeber), daran links und rechts die Einschübe.
/// Auf aktiven Netzen läuft ein Signal vom Bus zum Bauteil.
struct BoardView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.designTokens) private var tokens
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    let tools: [ToolDescriptor]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Text("U2 · devroeber")
                    .font(tokens.typography.meta.weight(.bold))
                    .foregroundStyle(tokens.palette.onPrimary)
                    .padding(.horizontal, tokens.spacing.m)
                    .padding(.vertical, tokens.spacing.xs)
                    .background(tokens.palette.gold, in: RoundedRectangle(cornerRadius: tokens.radius.chip, style: .continuous))
                Spacer()
            }
            ForEach(rows.indices, id: \.self) { index in
                let row = rows[index]
                HStack(spacing: 0) {
                    ForEach(0..<perSide, id: \.self) { slotIndex in
                        slot(slotIndex < row.left.count ? row.left[slotIndex] : nil, side: .leading)
                    }
                    Rectangle()
                        .fill(tokens.palette.gold)
                        .frame(width: 2)
                    ForEach(0..<perSide, id: \.self) { slotIndex in
                        slot(slotIndex < row.right.count ? row.right[slotIndex] : nil, side: .trailing)
                    }
                }
                .frame(height: 44)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Platine mit \(tools.count) Einschüben")
    }

    private struct Row { var left: [ToolDescriptor]; var right: [ToolDescriptor] }

    /// Hochformat: ein Einschub je Seite; Querformat: zwei je Seite.
    private var perSide: Int { verticalSizeClass == .compact ? 2 : 1 }

    private var rows: [Row] {
        stride(from: 0, to: tools.count, by: perSide * 2).map { index in
            let chunk = Array(tools[index..<min(index + perSide * 2, tools.count)])
            return Row(left: Array(chunk.prefix(perSide)), right: Array(chunk.dropFirst(perSide)))
        }
    }

    @ViewBuilder
    private func slot(_ tool: ToolDescriptor?, side: HorizontalEdge) -> some View {
        if let tool {
            let level = model.statusLevel(for: tool)
            HStack(spacing: 0) {
                if side == .trailing {
                    Trace(active: level == .online, towardsLeading: false, color: level.color(tokens.palette))
                    BoardChip(tool: tool, level: level)
                } else {
                    BoardChip(tool: tool, level: level)
                    Trace(active: level == .online, towardsLeading: true, color: level.color(tokens.palette))
                }
            }
        } else {
            Color.clear.frame(maxWidth: .infinity)
        }
    }
}

private struct BoardChip: View {
    @Environment(\.designTokens) private var tokens
    let tool: ToolDescriptor
    let level: StatusLevel

    var body: some View {
        ToolLink(tool: tool) {
            HStack(spacing: tokens.spacing.xs) {
                StatusDot(level)
                VStack(alignment: .leading, spacing: 0) {
                    Text(tool.part)
                        .font(tokens.typography.meta.weight(.bold))
                        .foregroundStyle(tokens.palette.gold)
                    Text(tool.title)
                        .font(tokens.typography.caption)
                        .foregroundStyle(tokens.palette.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, tokens.spacing.s)
            .frame(maxWidth: .infinity, minHeight: 38)
            .background(tokens.palette.groundDeep, in: RoundedRectangle(cornerRadius: tokens.radius.chip, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: tokens.radius.chip, style: .continuous)
                    .strokeBorder(tokens.palette.gold.opacity(0.45), lineWidth: 0.5)
            )
            .accessibilityElement(children: .combine)
            .accessibilityValue(level.label)
        }
    }
}

/// Leiterbahn zwischen Bus und Bauteil, mit wanderndem Lichtpunkt auf aktiven Netzen.
private struct Trace: View {
    @Environment(\.designTokens) private var tokens
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let active: Bool
    /// Signal läuft vom Bus nach links (true) oder nach rechts (false).
    let towardsLeading: Bool
    let color: Color

    var body: some View {
        ZStack {
            Rectangle()
                .fill(tokens.palette.gold.opacity(active ? 0.8 : 0.35))
                .frame(height: 1.5)
            if active && !reduceMotion {
                TimelineView(.animation) { timeline in
                    GeometryReader { proxy in
                        let duration = tokens.motion.signalDuration
                        let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: duration) / duration
                        let progress = towardsLeading ? 1 - phase : phase
                        Circle()
                            .fill(tokens.palette.cyanLight)
                            .frame(width: 5, height: 5)
                            .shadow(color: tokens.palette.cyan, radius: 3)
                            .position(x: proxy.size.width * progress, y: proxy.size.height / 2)
                    }
                }
            }
        }
        .frame(width: 22)
        .accessibilityHidden(true)
    }
}

/// Zählung je Zustand plus Stand der Messung.
struct StatusSummaryCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.designTokens) private var tokens

    var body: some View {
        SurfaceCard {
            VStack(alignment: .leading, spacing: tokens.spacing.m) {
                HStack(alignment: .top) {
                    Metric("\(model.count(.online))", label: "läuft", color: tokens.palette.mint)
                    Spacer()
                    Metric("\(model.count(.degraded))", label: "wartet", color: tokens.palette.amber)
                    Spacer()
                    Metric("\(model.count(.offline))", label: "gestört", color: tokens.palette.coral)
                    Spacer()
                    Metric("\(model.count(.unknown))", label: "keine Daten", color: tokens.palette.textMuted)
                }
                Text(stand)
                    .font(tokens.typography.meta)
                    .foregroundStyle(tokens.palette.textMuted)
            }
        }
    }

    private var stand: String {
        guard let date = model.lastHealthUpdate else { return "Status: keine Daten" }
        let base = "Stand \(date.formatted(date: .omitted, time: .standard)) · /api/tools/health"
        guard let traffic = model.traffic else { return base }
        return base + " · Anmeldeprüfungen \(traffic.rateLabel)"
    }
}
