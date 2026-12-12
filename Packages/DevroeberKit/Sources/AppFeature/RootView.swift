import SwiftUI
import DesignSystem

/// Einstieg der App: Login oder Haupt-Tabs.
public struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    public init() {}

    public var body: some View {
        Group {
            switch model.phase {
            case .launching:
                ProgressView()
                    .controlSize(.large)
            case .loggedOut:
                LoginView()
            case .loggedIn:
                MainTabView()
            }
        }
        .environment(\.designTokens, model.tokens)
        .tint(model.tokens.palette.accent)
        .animation(.smooth, value: model.phase)
        .task { await model.bootstrap() }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await model.didBecomeActive() }
            }
        }
    }
}
