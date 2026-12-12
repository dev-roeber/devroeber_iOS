import SwiftUI
import Core
import ToolKit
import DesignSystem
import WebTools

extension ToolDescriptor {
    /// Zone, über die das iPhone das Tool erreicht (für den Zonen-Tag in Listen).
    var entryZone: Zone { scope == .tailnet ? .tailnet : .public }
}

/// Öffnet Tools einheitlich: Vollbild-Module als Cover, alle anderen per Navigation.
struct ToolLink<Label: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(ToolPresenter.self) private var presenter
    let tool: ToolDescriptor
    @ViewBuilder let label: () -> Label

    var body: some View {
        if model.module(for: tool).presentation == .fullScreen {
            Button { presenter.fullScreenTool = tool } label: { label() }
                .buttonStyle(.plain)
        } else {
            NavigationLink(value: tool) { label() }
                .buttonStyle(.plain)
        }
    }
}

@MainActor
@Observable
final class ToolPresenter {
    var fullScreenTool: ToolDescriptor?
    /// Normales Tool, das außerhalb der Tabs geöffnet wird (Kurzbefehl, Siri).
    var pushedTool: ToolDescriptor?
}

/// Gemeinsame Hülle der Haupt-Tabs: dunkler Grund, Punktraster, Navigation zu Tools, Profil-Knopf.
struct SchaltwerkPage<Content: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(ProfileRouter.self) private var profile
    @Environment(\.designTokens) private var tokens
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    let title: String
    @ViewBuilder let content: () -> Content

    /// Querformat (Design Abschnitt 8): 58 pt Seitenrand.
    private var horizontalPadding: CGFloat {
        verticalSizeClass == .compact ? tokens.spacing.pageLandscape : tokens.spacing.page
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: tokens.spacing.l) {
                    StateBanners()
                    content()
                }
                .padding(.horizontal, horizontalPadding)
                .padding(.bottom, tokens.spacing.xxl)
            }
            .scrollContentBackground(.hidden)
            .background(SchaltwerkBackground().ignoresSafeArea())
            .refreshable { await model.refresh() }
            .navigationTitle(title)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        EventsView()
                    } label: {
                        Image(systemName: "list.bullet.rectangle")
                    }
                    .accessibilityLabel("Ereignisse")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { profile.isPresented = true } label: {
                        Text(String(model.user?.username.prefix(1).uppercased() ?? "?"))
                            .font(tokens.typography.rowTitle)
                            .frame(width: 28, height: 28)
                    }
                    .accessibilityLabel("Profil und Einstellungen")
                }
            }
            .navigationDestination(for: ToolDescriptor.self) { tool in
                model.module(for: tool).makeRootView(context: model.toolContext)
            }
        }
    }
}

@MainActor
@Observable
final class ProfileRouter {
    var isPresented = false
}

/// Zustände 1.7 Offline und Fehlerhinweise oberhalb des Inhalts.
struct StateBanners: View {
    @Environment(AppModel.self) private var model
    @Environment(\.designTokens) private var tokens

    var body: some View {
        if model.isOffline {
            banner(kicker: "Offline", color: tokens.palette.amber,
                   text: offlineText, symbol: "wifi.slash")
        } else if let error = model.lastError {
            banner(kicker: "Fehler", color: tokens.palette.coral, text: error, symbol: "exclamationmark.triangle")
        }
        if model.tailnetReachable == false && !model.isOffline {
            banner(kicker: "Tailnet getrennt", color: tokens.palette.coral,
                   text: "Tailnet-Tools sind nicht erreichbar. Ist Tailscale auf dem iPhone aktiv?",
                   symbol: "network.slash")
        }
    }

    private var offlineText: String {
        if let date = model.cachedAt {
            return "Keine Verbindung zu \(model.environment.host). Stand vom \(date.formatted(date: .abbreviated, time: .shortened)), Status: keine Daten."
        }
        return "Keine Verbindung zu \(model.environment.host). Status: keine Daten."
    }

    private func banner(kicker: String, color: Color, text: String, symbol: String) -> some View {
        SurfaceCard(padding: tokens.spacing.m) {
            HStack(alignment: .top, spacing: tokens.spacing.m) {
                Image(systemName: symbol).foregroundStyle(color)
                VStack(alignment: .leading, spacing: tokens.spacing.xs) {
                    Kicker(kicker, color: color)
                    Text(text)
                        .font(tokens.typography.caption)
                        .foregroundStyle(tokens.palette.textSecondary)
                }
                Spacer(minLength: 0)
                Button("Neu laden", systemImage: "arrow.clockwise") { Task { await model.refresh() } }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
            }
        }
    }
}

/// Zustand 1.4 Laden: Platzhalter-Zeilen statt Spinner.
struct SkeletonRows: View {
    @Environment(\.designTokens) private var tokens
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var count = 6
    @State private var pulse = false

    var body: some View {
        VStack(spacing: tokens.spacing.s) {
            ForEach(0..<count, id: \.self) { _ in
                RoundedRectangle(cornerRadius: tokens.radius.tile, style: .continuous)
                    .fill(tokens.palette.surface)
                    .frame(height: 52)
                    .opacity(pulse ? 0.5 : 1)
            }
        }
        .accessibilityLabel("Lädt")
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever()) { pulse = true }
        }
    }
}
