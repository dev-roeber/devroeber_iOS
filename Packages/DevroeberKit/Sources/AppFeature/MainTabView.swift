import SwiftUI
import ToolKit
import DesignSystem

enum AppTab: Hashable {
    case schaltwerk, einschuebe, fluss, search
}

/// Haupt-Tabs laut Design: Schaltwerk, Einschübe, Fluss und Suche als eigener Tab.
/// Profil und Einstellungen öffnen als Sheet über den Avatar-Knopf.
struct MainTabView: View {
    @Environment(AppModel.self) private var model
    @State private var selection: AppTab = .schaltwerk
    @State private var presenter = ToolPresenter()
    @State private var profile = ProfileRouter()

    var body: some View {
        TabView(selection: $selection) {
            Tab("Schaltwerk", systemImage: "cpu", value: AppTab.schaltwerk) {
                SchaltwerkView()
            }
            Tab("Einschübe", systemImage: "square.stack.3d.up", value: AppTab.einschuebe) {
                EinschuebeView()
            }
            Tab("Fluss", systemImage: "point.topleft.down.to.point.bottomright.curvepath", value: AppTab.fluss) {
                FlussView()
            }
            Tab(value: AppTab.search, role: .search) {
                ToolSearchView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .environment(presenter)
        .environment(profile)
        .fullScreenCover(item: $presenter.fullScreenTool) { tool in
            CoveredTool(tool: tool)
                .environment(model)
        }
        .sheet(item: $presenter.pushedTool) { tool in
            CoveredTool(tool: tool)
                .environment(model)
        }
        .task(id: model.requestedToolID) { openRequestedTool() }
        .onChange(of: model.tools) { openRequestedTool() }
        .sheet(isPresented: $profile.isPresented) {
            SettingsView()
                .presentationDetents([.large])
        }
    }

    /// Kurzbefehle und Siri öffnen Tools über `AppModel.requestedToolID`.
    private func openRequestedTool() {
        guard let id = model.requestedToolID, let tool = model.tools.first(where: { $0.id == id }) else { return }
        model.requestedToolID = nil
        if model.module(for: tool).presentation == .fullScreen {
            presenter.fullScreenTool = tool
        } else {
            presenter.pushedTool = tool
        }
    }
}

/// Tool außerhalb eines Tabs (z. B. aus einem Kurzbefehl), mit eigener Navigation.
private struct CoveredTool: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let tool: ToolDescriptor

    var body: some View {
        if model.module(for: tool).presentation == .fullScreen {
            model.module(for: tool).makeRootView(context: model.toolContext)
        } else {
            NavigationStack {
                model.module(for: tool).makeRootView(context: model.toolContext)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Schließen", systemImage: "xmark") { dismiss() }
                        }
                    }
            }
        }
    }
}
