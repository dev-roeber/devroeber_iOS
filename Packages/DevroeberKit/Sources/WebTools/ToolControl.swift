import SwiftUI
import Observation
import Core
import ToolKit
import DesignSystem
import ToolChrome

/// Native Status- und Steuerseite für Tools ohne eigene Oberfläche (KI-Chat, n8n, Shadowbroker,
/// Browser Runner, PhoneBox): Zustand, Signalweg, Steuerung, Weboberfläche nur auf Wunsch.
struct StatusToolPage: View {
    let descriptor: ToolDescriptor
    let context: ToolContext
    @State private var model: ToolControlModel
    @Environment(\.designTokens) private var tokens

    init(descriptor: ToolDescriptor, context: ToolContext) {
        self.descriptor = descriptor
        self.context = context
        _model = State(initialValue: ToolControlModel(api: context.api, descriptor: descriptor))
    }

    var body: some View {
        ToolPage(descriptor: descriptor, context: context, taglines: descriptor.vendor.map { [$0] } ?? [],
                 telemetryNote: model.health?.latencyMs.map { "jetzt \(Int($0)) ms" }) {
            statusCard
            if let message = model.message {
                SurfaceCard(padding: tokens.spacing.m) {
                    Text(message).font(tokens.typography.caption).foregroundStyle(tokens.palette.textSecondary)
                }
            }
            if model.canControl {
                Kicker("Steuerung")
                HStack(spacing: tokens.spacing.s) {
                    ForEach(ToolAction.allCases, id: \.self) { action in
                        ControlButton(action: action, model: model)
                    }
                }
            }
            Text("Für dieses Tool gibt es noch keine eigene App-Oberfläche. Die Weboberfläche bleibt als Notlösung erreichbar.")
                .font(tokens.typography.meta)
                .foregroundStyle(tokens.palette.textMuted)
        } actions: {
            NavigationLink {
                WebToolScreen(descriptor: descriptor, context: context, immersive: false)
            } label: {
                Label("Weboberfläche öffnen", systemImage: "safari").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
        }
        .refreshable { await model.refresh() }
        .task { await model.refresh() }
    }

    private var statusCard: some View {
        SurfaceCard {
            VStack(alignment: .leading, spacing: tokens.spacing.m) {
                HStack(spacing: tokens.spacing.s) {
                    StatusDot(level)
                    Text(stateText).font(tokens.typography.caption.weight(.semibold)).foregroundStyle(tokens.palette.text)
                    Spacer()
                    if descriptor.adminOnly { Badge("nur Admin", tint: tokens.palette.gold) }
                }
                HStack(alignment: .top) {
                    Metric(model.health?.latencyMs.map { "\(Int($0)) ms" } ?? "–", label: "Antwortzeit")
                    Spacer()
                    Metric(model.health?.httpStatus.map(String.init) ?? "–", label: "HTTP")
                    Spacer()
                    Metric(model.health?.controllable == true ? "ja" : "nein", label: "steuerbar")
                }
                if let detail = model.health?.detail, !detail.isEmpty {
                    Text(detail).font(tokens.typography.meta).foregroundStyle(tokens.palette.textMuted)
                }
            }
        }
    }

    private var level: StatusLevel {
        guard let health = model.health else { return .unknown }
        return Self.statusLevel(health.level)
    }

    static func statusLevel(_ level: ToolHealth.Level) -> StatusLevel {
        switch level {
        case .online: .online
        case .degraded: .degraded
        case .offline: .offline
        case .unknown: .unknown
        }
    }

    private var stateText: String {
        guard model.loadedOnce else { return "Lade …" }
        guard let health = model.health else { return "Keine Daten" }
        if health.isStopped { return "Beendet" }
        return health.label ?? Self.statusLevel(health.level).label
    }
}

private struct ControlButton: View {
    let action: ToolAction
    let model: ToolControlModel
    @State private var confirm = false

    var body: some View {
        Button {
            if action == .stop { confirm = true } else { Task { await model.perform(action) } }
        } label: {
            if model.busy == action {
                ProgressView().frame(maxWidth: .infinity)
            } else {
                Label(action.label, systemImage: action.symbol).frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.glass)
        .disabled(model.busy != nil)
        .confirmationDialog("\(model.descriptor.title) beenden?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Beenden", role: .destructive) { Task { await model.perform(.stop) } }
        }
    }
}

/// Status-/Steuerseite statt direkter Weboberfläche für die übrigen Tools.
public struct StatusToolFactory: ToolModuleFactory {
    public let name = "status"
    public let toolIDs: Set<String>

    public init(toolIDs: Set<String>) {
        self.toolIDs = toolIDs
    }

    public func canHandle(_ descriptor: ToolDescriptor) -> Bool { toolIDs.contains(descriptor.id) }

    public func makeModule(for descriptor: ToolDescriptor) -> any ToolModule { StatusToolModule(descriptor: descriptor) }
}

struct StatusToolModule: ToolModule {
    let descriptor: ToolDescriptor
    @MainActor func makeRootView(context: ToolContext) -> AnyView {
        AnyView(StatusToolPage(descriptor: descriptor, context: context))
    }
}
