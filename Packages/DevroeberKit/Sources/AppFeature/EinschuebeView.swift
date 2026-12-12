import SwiftUI
import Core
import ToolKit
import DesignSystem

/// Tab 2.2 „Einschübe“: alle Tools gruppiert, je Zeile Bauteil, Name, Zone, Messwert, LED-Trio.
struct EinschuebeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.designTokens) private var tokens

    var body: some View {
        SchaltwerkPage(title: "Einschübe") {
            PageHeader(kicker: "Einschübe · \(model.tools.count)", title: "Einschübe",
                       subtitle: "\(model.count(.online))/\(model.tools.count) aktiv")
            if model.isInitialLoad {
                SkeletonRows()
            } else if model.tools.isEmpty {
                EmptyToolsCard()
            } else {
                ToolGroupList(tools: model.tools)
            }
        }
    }
}

/// Gruppierte Einschub-Liste, auch in der Suche verwendet.
struct ToolGroupList: View {
    @Environment(\.designTokens) private var tokens
    let tools: [ToolDescriptor]

    var body: some View {
        ForEach(ToolGroup.allCases, id: \.self) { group in
            let items = tools.filter { $0.group == group }
            if !items.isEmpty {
                VStack(alignment: .leading, spacing: tokens.spacing.s) {
                    Kicker(group.rawValue)
                    SurfaceCard(padding: 0) {
                        VStack(spacing: 0) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, tool in
                                ToolLink(tool: tool) { EinschubRow(tool: tool) }
                                if index < items.count - 1 {
                                    Rectangle()
                                        .fill(tokens.palette.surfaceLine.opacity(0.6))
                                        .frame(height: 0.5)
                                        .padding(.leading, tokens.spacing.l)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

struct EinschubRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.designTokens) private var tokens
    let tool: ToolDescriptor

    var body: some View {
        let level = model.statusLevel(for: tool)
        HStack(spacing: tokens.spacing.m) {
            PartTag(tool.part)
            VStack(alignment: .leading, spacing: tokens.spacing.xxs) {
                HStack(spacing: tokens.spacing.xs) {
                    Text(tool.title)
                        .font(tokens.typography.rowTitle)
                        .foregroundStyle(tokens.palette.text)
                        .lineLimit(1)
                    if tool.adminOnly {
                        Image(systemName: "lock.fill")
                            .font(.caption2)
                            .foregroundStyle(tokens.palette.textMuted)
                            .accessibilityLabel("nur Admin")
                    }
                }
                Text(tool.wiring?.port ?? tool.displayAddress)
                    .font(tokens.typography.meta)
                    .foregroundStyle(tokens.palette.textMuted)
                    .lineLimit(1)
            }
            Spacer(minLength: tokens.spacing.s)
            ZoneTag(tool.entryZone)
            Text(metric(level))
                .font(tokens.typography.meta)
                .foregroundStyle(level == .unknown ? tokens.palette.textMuted : tokens.palette.textSecondary)
                .monospacedDigit()
                .frame(minWidth: 58, alignment: .trailing)
            LEDTrio(level)
        }
        .padding(.horizontal, tokens.spacing.l)
        .padding(.vertical, tokens.spacing.m)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(level.label)
    }

    private func metric(_ level: StatusLevel) -> String {
        guard let health = model.health(for: tool) else { return "keine Daten" }
        if let latency = health.latencyMs { return "\(Int(latency)) ms" }
        if let status = health.httpStatus { return "HTTP \(status)" }
        return level.label
    }
}

struct EmptyToolsCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.designTokens) private var tokens

    var body: some View {
        SurfaceCard {
            VStack(alignment: .leading, spacing: tokens.spacing.s) {
                Kicker("Keine Einschübe")
                Text("Der Server hat keine Tools für dein Konto geliefert.")
                    .font(tokens.typography.body)
                    .foregroundStyle(tokens.palette.textSecondary)
                Button("Neu laden") { Task { await model.refresh() } }
                    .buttonStyle(.glass)
            }
        }
    }
}
