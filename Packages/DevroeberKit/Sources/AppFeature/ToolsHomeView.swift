import SwiftUI
import Core
import ToolKit
import DesignSystem

struct ToolsHomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            ToolList(tools: model.tools)
                .navigationTitle("devroeber")
                .refreshable { await model.refresh() }
                .overlay {
                    if model.tools.isEmpty {
                        if model.isRefreshing {
                            ProgressView()
                        } else {
                            ContentUnavailableView {
                                Label("Keine Tools", systemImage: "square.dashed")
                            } description: {
                                Text(model.lastError ?? "Der Server hat keine Tools für dein Konto geliefert.")
                            } actions: {
                                Button("Neu laden") { Task { await model.refresh() } }
                                    .buttonStyle(.glass)
                            }
                        }
                    }
                }
        }
    }
}

/// Gruppierte, dichte Tool-Liste. Wird in Übersicht und Suche verwendet.
struct ToolList: View {
    @Environment(AppModel.self) private var model
    let tools: [ToolDescriptor]
    @State private var fullScreenTool: ToolDescriptor?

    var body: some View {
        List {
            section("Priorität", tools.filter { $0.tier == .priority })
            section("Weitere", tools.filter { $0.tier == .later })
        }
        .listStyle(.insetGrouped)
        .navigationDestination(for: ToolDescriptor.self) { tool in
            model.module(for: tool).makeRootView(context: model.toolContext)
        }
        .fullScreenCover(item: $fullScreenTool) { tool in
            model.module(for: tool).makeRootView(context: model.toolContext)
                .environment(model)
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ items: [ToolDescriptor]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items) { tool in
                    if model.module(for: tool).presentation == .fullScreen {
                        Button { fullScreenTool = tool } label: { ToolRow(tool: tool) }
                            .foregroundStyle(.primary)
                    } else {
                        NavigationLink(value: tool) { ToolRow(tool: tool) }
                    }
                }
            }
        }
    }
}

struct ToolRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.designTokens) private var tokens
    let tool: ToolDescriptor

    var body: some View {
        HStack(spacing: tokens.spacing.m) {
            ToolIcon(tool.symbol)
            VStack(alignment: .leading, spacing: tokens.spacing.xxs) {
                Text(tool.title)
                    .font(tokens.typography.rowTitle)
                    .lineLimit(1)
                Text(tool.displayAddress)
                    .font(tokens.typography.metric)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: tokens.spacing.s)
            if tool.scope == .tailnet {
                Badge("Tailnet", tint: tokens.palette.tailnet)
            }
            HStack(spacing: tokens.spacing.xs) {
                if let latency = model.health(for: tool)?.latencyMs {
                    Text("\(Int(latency)) ms")
                        .font(tokens.typography.metric)
                        .foregroundStyle(.secondary)
                }
                StatusDot(model.statusLevel(for: tool))
            }
        }
        .padding(.vertical, tokens.spacing.xxs)
        .accessibilityElement(children: .combine)
    }
}
