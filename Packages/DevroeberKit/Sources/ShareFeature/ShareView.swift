#if canImport(UIKit) && os(iOS)
import SwiftUI
import UIKit
import DesignSystem

/// Teilen-Blatt im Schaltwerk-Stil: Inhalt, Ziele, Fortschritt, Ergebnis.
public struct ShareView: View {
    @State private var model: ShareModel
    let items: [NSExtensionItem]
    let close: () -> Void
    private let tokens = DesignTokens()

    public init(items: [NSExtensionItem], close: @escaping () -> Void) {
        self.items = items
        self.close = close
        _model = State(initialValue: ShareModel())
    }

    public var body: some View {
        NavigationStack {
            List {
                contentSection
                switch model.phase {
                case .loading:
                    Section { ProgressView("Inhalt wird gelesen …") }
                case .needsLogin:
                    Section {
                        Label("Bitte zuerst in der devroeber-App anmelden.", systemImage: "person.crop.circle.badge.exclamationmark")
                    }
                case .ready:
                    targetsSection
                case .running(let text):
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(text)
                            if let fraction = model.fraction {
                                ProgressView(value: fraction).tint(tokens.palette.cyan)
                            } else {
                                ProgressView()
                            }
                        }
                    } footer: {
                        Text("Bitte dieses Fenster offen lassen, bis der Upload fertig ist.")
                    }
                case .done(let text, let links):
                    Section {
                        Label(text, systemImage: "checkmark.circle.fill").foregroundStyle(tokens.palette.mint)
                        ForEach(links, id: \.self) { link in
                            Text(link).font(.footnote.monospaced()).textSelection(.enabled)
                        }
                        if !links.isEmpty {
                            Button("Erneut kopieren", systemImage: "doc.on.doc") { model.copy(links) }
                        }
                    }
                case .failed(let text):
                    Section {
                        Label(text, systemImage: "exclamationmark.triangle.fill").foregroundStyle(tokens.palette.signalRed)
                        if !model.content.isEmpty {
                            Button("Zurück zur Auswahl") { Task { await model.load(items) } }
                        }
                    }
                }
            }
            .navigationTitle("devroeber")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isFinished ? "Fertig" : "Abbrechen") {
                        model.cleanUp()
                        close()
                    }
                    .disabled(model.isBusy)
                }
            }
        }
        .tint(tokens.palette.cyan)
        .task { await model.load(items) }
    }

    private var isFinished: Bool { if case .done = model.phase { true } else { false } }

    @ViewBuilder
    private var contentSection: some View {
        let content = model.content
        if !content.isEmpty {
            Section("Geteilt") {
                if let url = content.webURL, content.files.isEmpty {
                    Label(url.absoluteString, systemImage: "globe").lineLimit(2)
                }
                ForEach(content.files) { file in
                    Label(file.url.lastPathComponent, systemImage: icon(file.kind)).lineLimit(1)
                }
            }
        }
    }

    private var targetsSection: some View {
        Section("Senden an") {
            ForEach(model.content.targets) { target in
                Button {
                    Task { await model.run(target) }
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(target.title).foregroundStyle(.primary)
                            Text(target.detail).font(.caption).foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: target.systemImage).foregroundStyle(tokens.palette.gold)
                    }
                }
            }
        }
    }

    private func icon(_ kind: ShareContent.Kind) -> String {
        switch kind {
        case .image: "photo"
        case .video: "film"
        case .audio: "waveform"
        case .other: "doc"
        }
    }
}

/// Einstieg für die Erweiterung: hostet `ShareView` und beendet die Anfrage beim Schließen.
open class ShareHostController: UIViewController {
    open override func viewDidLoad() {
        super.viewDidLoad()
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        let host = UIHostingController(rootView: ShareView(items: items) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        })
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }
}
#endif
