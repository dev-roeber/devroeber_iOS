import SwiftUI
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
            model.module(for: tool).makeRootView(context: model.toolContext)
                .environment(model)
        }
        .sheet(isPresented: $profile.isPresented) {
            SettingsView()
                .presentationDetents([.large])
        }
    }
}
