import SwiftUI
import UIKit
import WebKit
import Core
import ToolKit
import DesignSystem

struct WebToolScreen: View {
    let descriptor: ToolDescriptor
    let immersive: Bool
    @State private var model: WebToolModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.designTokens) private var tokens

    init(descriptor: ToolDescriptor, context: ToolContext, immersive: Bool) {
        self.descriptor = descriptor
        self.immersive = immersive
        _model = State(initialValue: WebToolModel(descriptor: descriptor, context: context))
    }

    var body: some View {
        content
            .task { await model.start() }
            .sheet(item: $model.downloadedFile) { file in
                ActivityView(items: [file.url])
                    .presentationDetents([.medium, .large])
            }
    }

    @ViewBuilder
    private var content: some View {
        if immersive {
            webLayer
                .ignoresSafeArea()
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
                .overlay(alignment: .topTrailing) {
                    FloatingGlassControls {
                        Button("Neu laden", systemImage: "arrow.clockwise") { model.reload() }
                        Button("Schließen", systemImage: "xmark") { dismiss() }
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
                    }
                }
        }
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
