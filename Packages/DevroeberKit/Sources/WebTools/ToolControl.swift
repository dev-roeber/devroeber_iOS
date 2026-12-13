import SwiftUI
import Observation
import Core
import ToolKit
import DesignSystem

/// Status und Steuerung eines Tools über das Dashboard (`/api/tools/health`, `/api/tools/control`).
/// Steuern dürfen nur Admins; der Dienst prüft das zusätzlich.
@MainActor
@Observable
public final class ToolControlModel {
    public private(set) var health: ToolHealth?
    public private(set) var isAdmin = false
    public private(set) var busy: ToolAction?
    public private(set) var message: String?
    public private(set) var loadedOnce = false

    let api: APIClient
    let descriptor: ToolDescriptor

    public init(api: APIClient, descriptor: ToolDescriptor) {
        self.api = api
        self.descriptor = descriptor
    }

    public var canControl: Bool { isAdmin && health?.controllable == true }

    public func refresh() async {
        isAdmin = await api.currentUser?.isAdmin ?? false
        if let response = try? await api.send(HubAPI.toolHealth) {
            health = response.tools.first { $0.name == descriptor.healthName }
        }
        loadedOnce = true
    }

    public func perform(_ action: ToolAction) async {
        busy = action
        defer { busy = nil }
        do {
            _ = try await api.send(HubAPI.control(tool: descriptor.title, action: action))
            message = "\(descriptor.title): \(action.label) angefordert."
            // Dienste brauchen einige Sekunden; danach Status neu lesen.
            try? await Task.sleep(for: .seconds(4))
            await refresh()
        } catch {
            message = error.localizedDescription
        }
    }
}

/// Menü Starten/Beenden/Neu starten (nur sichtbar, wenn steuerbar und Admin). Beenden fragt nach.
public struct ToolControlMenu: View {
    let model: ToolControlModel
    @State private var confirmStop = false

    public init(model: ToolControlModel) {
        self.model = model
    }

    public var body: some View {
        if model.canControl {
            Menu {
                ForEach(ToolAction.allCases, id: \.self) { action in
                    Button(action.label, systemImage: action.symbol, role: action == .stop ? .destructive : nil) {
                        if action == .stop { confirmStop = true } else { Task { await model.perform(action) } }
                    }
                }
            } label: {
                if model.busy != nil {
                    ProgressView()
                } else {
                    Label("Steuern", systemImage: "power")
                }
            }
            .disabled(model.busy != nil)
            .confirmationDialog("\(model.descriptor.title) beenden?", isPresented: $confirmStop, titleVisibility: .visible) {
                Button("Beenden", role: .destructive) { Task { await model.perform(.stop) } }
            }
        }
    }
}

/// Native Status- und Steuerseite für Tools ohne eigene Oberfläche (KI-Chat, n8n, Shadowbroker,
/// Browser Runner, PhoneBox): Zustand, Signalweg, Steuerung, Weboberfläche nur auf Wunsch.
struct StatusToolPage: View {
    let descriptor: ToolDescriptor
    let context: ToolContext
    @State private var model: ToolControlModel
    @State private var showInfo = false
    @Environment(\.designTokens) private var tokens
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    init(descriptor: ToolDescriptor, context: ToolContext) {
        self.descriptor = descriptor
        self.context = context
        _model = State(initialValue: ToolControlModel(api: context.api, descriptor: descriptor))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: tokens.spacing.l) {
                PageHeader(kicker: "\(descriptor.part) · \(descriptor.id) · \(descriptor.wiring?.port ?? "")",
                           title: descriptor.title, subtitle: descriptor.displayAddress)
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
                Kicker("Signalweg")
                SurfaceCard {
                    Button { showInfo = true } label: {
                        Label("Signalweg und Zonen anzeigen", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .font(tokens.typography.caption)
                }
                Text("Für dieses Tool gibt es noch keine eigene App-Oberfläche. Die Weboberfläche bleibt als Notlösung erreichbar.")
                    .font(tokens.typography.meta)
                    .foregroundStyle(tokens.palette.textMuted)
            }
            .padding(.horizontal, verticalSizeClass == .compact ? tokens.spacing.pageLandscape : tokens.spacing.page)
            .padding(.bottom, 120)
        }
        .background(SchaltwerkBackground().ignoresSafeArea())
        .navigationTitle(descriptor.title)
        .toolbarTitleDisplayMode(.inline)
        .refreshable { await model.refresh() }
        .task { await model.refresh() }
        .sheet(isPresented: $showInfo) { ToolInfoSheet(descriptor: descriptor) }
        .safeAreaInset(edge: .bottom) {
            NavigationLink {
                WebToolScreen(descriptor: descriptor, context: context, immersive: false)
            } label: {
                Label("Weboberfläche öffnen", systemImage: "safari").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .controlSize(.large)
            .padding(.horizontal, tokens.spacing.page)
            .padding(.bottom, tokens.spacing.s)
        }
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
