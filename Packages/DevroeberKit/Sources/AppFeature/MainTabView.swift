import SwiftUI

enum AppTab: Hashable {
    case tools, status, settings, search
}

struct MainTabView: View {
    @State private var selection: AppTab = .tools

    var body: some View {
        TabView(selection: $selection) {
            Tab("Tools", systemImage: "square.grid.2x2", value: AppTab.tools) {
                ToolsHomeView()
            }
            Tab("Status", systemImage: "waveform.path.ecg", value: AppTab.status) {
                StatusView()
            }
            Tab("Einstellungen", systemImage: "gearshape", value: AppTab.settings) {
                SettingsView()
            }
            Tab(value: AppTab.search, role: .search) {
                ToolSearchView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
    }
}
