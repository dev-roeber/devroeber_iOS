import SwiftUI
import DesignSystem

/// Einstieg der App: Login oder Haupt-Tabs, durchgehend im dunklen Schaltwerk-Design.
public struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    public init() {}

    public var body: some View {
        Group {
            switch model.phase {
            case .launching:
                LaunchView()
            case .loggedOut:
                LoginView()
            case .loggedIn:
                MainTabView()
            }
        }
        .environment(\.designTokens, model.tokens)
        .tint(model.tokens.palette.cyan)
        .preferredColorScheme(.dark)
        .animation(.smooth, value: model.phase)
        .task { await model.bootstrap() }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await model.didBecomeActive() }
            }
        }
    }
}

/// Zustand 1.4 Laden beim Start.
private struct LaunchView: View {
    @Environment(\.designTokens) private var tokens

    var body: some View {
        VStack(spacing: tokens.spacing.m) {
            Kicker("Schaltwerk · startet")
            ProgressView().controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SchaltwerkBackground().ignoresSafeArea())
    }
}
