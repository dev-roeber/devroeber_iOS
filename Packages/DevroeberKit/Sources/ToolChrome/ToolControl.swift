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

    public let api: APIClient
    public let descriptor: ToolDescriptor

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

public extension StatusLevel {
    init(_ level: ToolHealth.Level) {
        switch level {
        case .online: self = .online
        case .degraded: self = .degraded
        case .offline: self = .offline
        case .unknown: self = .unknown
        }
    }
}

