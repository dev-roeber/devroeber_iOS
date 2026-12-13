import SwiftUI
import UIKit
import WebKit
import Core
import ToolKit
import DesignSystem
import ToolChrome
import AppleIntelligence

struct WebToolScreen: View {
    let descriptor: ToolDescriptor
    let immersive: Bool
    @State private var model: WebToolModel
    @Environment(\.dismiss) private var dismiss
    @State private var showInfo = false
    @Environment(\.designTokens) private var tokens
    @State private var digestText: DigestText?
    @State private var control: ToolControlModel
    @State private var showKeys = true
    @State private var keyHint: String?

    init(descriptor: ToolDescriptor, context: ToolContext, immersive: Bool) {
        self.descriptor = descriptor
        self.immersive = immersive
        _model = State(initialValue: WebToolModel(descriptor: descriptor, context: context))
        _control = State(initialValue: ToolControlModel(api: context.api, descriptor: descriptor))
    }

    var body: some View {
        content
            .task { await model.start() }
            .task { await control.refresh() }
            .sheet(item: $model.downloadedFile) { file in
                ActivityView(items: [file.url])
                    .presentationDetents([.medium, .large])
            }
            .sheet(item: $digestText) { item in
                DigestSheet(text: item.text)
            }
            .sheet(isPresented: $showInfo) {
                ToolInfoSheet(descriptor: descriptor)
            }
    }

    @ViewBuilder
    private var content: some View {
        if immersive {
            webLayer
                .ignoresSafeArea()
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
                .overlay(alignment: .topLeading) {
                    // Design 8.9: Zurück und Route mit Antwortzeit oben links.
                    HStack(spacing: tokens.spacing.s) {
                        Button("Schließen", systemImage: "chevron.backward") { dismiss() }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.glass)
                        Text(routeText)
                            .font(tokens.typography.meta)
                            .foregroundStyle(tokens.palette.text)
                            .padding(.horizontal, tokens.spacing.s)
                            .padding(.vertical, tokens.spacing.xs)
                            .glassEffect(.regular, in: .capsule)
                    }
                    .padding(tokens.spacing.m)
                }
                .overlay(alignment: .bottom) {
                    keyBar.padding(.bottom, tokens.spacing.m)
                }
                .overlay(alignment: .topTrailing) {
                    FloatingGlassControls {
                        Button("Signalweg", systemImage: "info.circle") { showInfo = true }
                        // Windows-VM/Firefox: Starten, Beenden, Neu starten über das Dashboard (nur Admin).
                        ToolControlMenu(model: control)
                        Button("Neu laden", systemImage: "arrow.clockwise") { model.reload() }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .padding(tokens.spacing.m)
                }
        } else {
            webLayer
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(descriptor.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Signalweg", systemImage: "info.circle") { showInfo = true }
                    }
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button("Zurück", systemImage: "chevron.backward") { model.webView.goBack() }
                            .disabled(!model.canGoBack)
                        Button("Vor", systemImage: "chevron.forward") { model.webView.goForward() }
                            .disabled(!model.canGoForward)
                    }
                    ToolbarSpacer(.flexible, placement: .bottomBar)
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button("Neu laden", systemImage: "arrow.clockwise") { model.reload() }
                        ShareLink(item: model.webView.url ?? descriptor.url)
                        if descriptor.id == "diktat" {
                            Button("Zusammenfassen", systemImage: "sparkles") {
                                Task { digestText = DigestText(text: await model.transcriptText()) }
                            }
                        }
                    }
                }
        }
    }

    /// „TS0:8006 · 23 ms“: Port aus der Verdrahtung, Antwortzeit aus `/api/tools/health`.
    private var routeText: String {
        let port = descriptor.wiring?.port ?? descriptor.part
        guard let latency = control.health?.latencyMs else { return port }
        return "\(port) · \(Int(latency.rounded())) ms"
    }

    /// Glas-Tastenleiste für noVNC (Design 8.9), einklappbar.
    @ViewBuilder
    private var keyBar: some View {
        GlassEffectContainer {
            HStack(spacing: tokens.spacing.s) {
                if showKeys {
                    keyButton("Strg+Alt+Entf", .ctrlAltDel)
                    keyButton("Tastatur", .keyboard)
                    Button("Ablage") {
                        let text = UIPasteboard.general.string ?? ""
                        Task { await send(.pasteText(text), hint: text.isEmpty ? "Ablage ist leer" : "Ablage gesendet") }
                    }
                    keyButton("Esc", .escape)
                    keyButton("Tab", .tab)
                }
                Button(showKeys ? "Leiste einklappen" : "Tasten", systemImage: showKeys ? "arrow.down.right.and.arrow.up.left" : "keyboard") {
                    withAnimation(.snappy) { showKeys.toggle() }
                }
                .labelStyle(.iconOnly)
            }
            .font(tokens.typography.caption.weight(.semibold))
            .buttonStyle(.glass)
        }
        .overlay(alignment: .top) {
            if let keyHint {
                Text(keyHint)
                    .font(tokens.typography.meta)
                    .padding(.horizontal, tokens.spacing.s)
                    .padding(.vertical, tokens.spacing.xs)
                    .glassEffect(.regular, in: .capsule)
                    .offset(y: -36)
                    .transition(.opacity)
            }
        }
    }

    private func keyButton(_ title: String, _ key: NoVNCKey) -> some View {
        Button(title) {
            Task { await send(key, hint: nil) }
        }
    }

    private func send(_ key: NoVNCKey, hint: String?) async {
        let ok = await model.noVNC(key)
        withAnimation { keyHint = ok ? hint : "Diese Oberfläche hat keine noVNC-Leiste" }
        guard keyHint != nil else { return }
        try? await Task.sleep(for: .seconds(2))
        withAnimation { keyHint = nil }
    }

    private var webLayer: some View {
        WebViewContainer(webView: model.webView)
            .overlay(alignment: .top) {
                if model.isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .padding(tokens.spacing.s)
                }
            }
            .overlay {
                if let problem = model.httpProblem, model.errorMessage == nil {
                    HTTPProblemView(problem: problem, descriptor: descriptor,
                                    retry: { model.reload() },
                                    showPage: { model.httpProblem = nil })
                }
            }
            .overlay {
                if let message = model.errorMessage {
                    ContentUnavailableView {
                        Label("Nicht erreichbar", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(message)
                    } actions: {
                        Button("Erneut versuchen") { model.reload() }
                            .buttonStyle(.glassProminent)
                    }
                    .background(.background)
                }
            }
    }
}

/// Zustände 1.5 „Dienst gestört (502)“ und 1.6 „Kein Zugriff (403)“.
private struct HTTPProblemView: View {
    let problem: HTTPProblem
    let descriptor: ToolDescriptor
    let retry: () -> Void
    let showPage: () -> Void
    @Environment(\.designTokens) private var tokens

    var body: some View {
        VStack(alignment: .leading, spacing: tokens.spacing.l) {
            Kicker(kicker, color: tokens.palette.coral)
            Text(title)
                .font(tokens.typography.pageTitle)
                .foregroundStyle(tokens.palette.text)
            Text(message)
                .font(tokens.typography.body)
                .foregroundStyle(tokens.palette.textSecondary)
            SurfaceCard {
                HStack(spacing: tokens.spacing.s) {
                    PartTag(descriptor.part)
                    Text(descriptor.title).font(tokens.typography.rowTitle)
                    Spacer()
                    if let port = descriptor.wiring?.port {
                        Text(port).font(tokens.typography.meta).foregroundStyle(tokens.palette.textMuted)
                    }
                    StatusDot(.offline)
                }
            }
            Spacer()
            Button(action: retry) {
                Text("Erneut versuchen").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            Button(action: showPage) {
                Text("Seite trotzdem anzeigen").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .controlSize(.large)
        }
        .padding(tokens.spacing.page)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(SchaltwerkBackground())
    }

    private var kicker: String {
        switch problem {
        case .forbidden: "403 · Kein Zugriff"
        case .badGateway(let status): "\(status) · Dienst gestört"
        }
    }

    private var title: String {
        switch problem {
        case .forbidden: "Kein Zugriff"
        case .badGateway: "Dienst antwortet nicht"
        }
    }

    private var message: String {
        switch problem {
        case .forbidden:
            descriptor.adminOnly ? "\(descriptor.title) ist nur für Admins freigegeben." : "Der Server verweigert den Zugriff auf \(descriptor.title)."
        case .badGateway:
            "Caddy erreicht \(descriptor.title) gerade nicht. Der Dienst ist vermutlich gestoppt oder startet neu."
        }
    }
}

private struct DigestText: Identifiable {
    let id = UUID()
    let text: String
}

private struct WebViewContainer: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

private struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
