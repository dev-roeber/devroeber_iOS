import SwiftUI
import Core
import ToolKit
import DesignSystem

struct StatusView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.designTokens) private var tokens

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: tokens.spacing.xl) {
                        metric("Online", count(.online), tokens.palette.online)
                        metric("Gestört", count(.degraded), tokens.palette.degraded)
                        metric("Offline", count(.offline), tokens.palette.offline)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } footer: {
                    if let updated = model.lastHealthUpdate {
                        Text("Stand \(updated.formatted(date: .omitted, time: .standard))")
                    }
                }

                Section("Dienste") {
                    ForEach(sortedTools) { tool in
                        HStack(spacing: tokens.spacing.m) {
                            StatusDot(model.statusLevel(for: tool))
                            Text(tool.title)
                                .lineLimit(1)
                            Spacer()
                            if let health = model.health(for: tool) {
                                if let code = health.httpStatus {
                                    Text("\(code)")
                                        .font(tokens.typography.metric)
                                        .foregroundStyle(.secondary)
                                }
                                if let latency = health.latencyMs {
                                    Text("\(Int(latency)) ms")
                                        .font(tokens.typography.metric)
                                        .frame(minWidth: 56, alignment: .trailing)
                                }
                            } else {
                                Text("–").foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Status")
            .refreshable { await model.refreshHealth() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Aktualisieren", systemImage: "arrow.clockwise") {
                        Task { await model.refreshHealth() }
                    }
                }
            }
        }
    }

    private var sortedTools: [ToolDescriptor] {
        model.tools.sorted { lhs, rhs in
            let l = rank(model.statusLevel(for: lhs)), r = rank(model.statusLevel(for: rhs))
            return l == r ? lhs.title < rhs.title : l < r
        }
    }

    private func rank(_ level: StatusLevel) -> Int {
        switch level {
        case .offline: 0
        case .degraded: 1
        case .unknown: 2
        case .online: 3
        }
    }

    private func count(_ level: StatusLevel) -> Int {
        model.tools.filter { model.statusLevel(for: $0) == level }.count
    }

    private func metric(_ title: String, _ value: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: tokens.spacing.xxs) {
            Text("\(value)")
                .font(.system(.title, design: .monospaced).weight(.semibold))
                .foregroundStyle(color)
                .contentTransition(.numericText())
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
