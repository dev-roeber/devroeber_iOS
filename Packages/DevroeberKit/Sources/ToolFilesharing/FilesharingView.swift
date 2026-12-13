#if canImport(SwiftUI)
import SwiftUI
import UniformTypeIdentifiers
import Core
import ToolKit
import DesignSystem
import ToolChrome

/// Native Filesharing-Seite (U8): Senden mit Download-Links, Empfangslinks und Inbox.
struct FilesharingView: View {
    let descriptor: ToolDescriptor
    let context: ToolContext
    @State private var model: FilesharingModel
    @State private var mode: Mode = .send
    @State private var showImporter = false
    @State private var retentionDays: Double = 7
    @State private var showReceiveSheet = false
    @State private var shareItem: ShareItem?
    @State private var pendingDelete: PendingDelete?
    @Environment(\.designTokens) private var tokens

    enum Mode: String, CaseIterable, Identifiable {
        case send = "Senden"
        case receive = "Empfangen"
        case inbox = "Postfach"
        var id: String { rawValue }
    }

    init(descriptor: ToolDescriptor, context: ToolContext) {
        self.descriptor = descriptor
        self.context = context
        _model = State(initialValue: FilesharingModel(api: context.api))
    }

    var body: some View {
        ToolPage(descriptor: descriptor, context: context, taglines: ["Senden 10 GiB/Datei", "Empfangen 2 GiB"] + (model.loadedOnce ? [summary] : []) + quotaTagline,
                 telemetryNote: "\(model.uploads.count) Uploads") {
                Picker("Ansicht", selection: $mode) {
                    ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                if let error = model.errorText {
                    errorCard(error)
                }

                switch mode {
                case .send: sendSection
                case .receive: receiveSection
                case .inbox: inboxSection
                }
        } actions: {
            primaryAction
        }
        .refreshable { await model.reload() }
        .task { if !model.loadedOnce { await model.reload() } }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            for url in urls {
                Task { await model.send(fileAt: url, retentionDays: retentionDays, maxDownloads: nil) }
            }
        }
        .sheet(isPresented: $showReceiveSheet) {
            ReceiveLinkSheet(model: model) { url in shareItem = ShareItem(text: url) }
        }
        .sheet(item: $shareItem) { item in
            ShareSheet(items: [item.payload])
                .presentationDetents([.medium, .large])
        }
        .confirmationDialog(pendingDelete?.title ?? "", isPresented: Binding(
            get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), titleVisibility: .visible) {
            Button("Löschen", role: .destructive) {
                guard let pending = pendingDelete else { return }
                Task { await pending.action() }
            }
        }
    }

    private var quotaTagline: [String] {
        guard let quota = model.quota else { return [] }
        return ["\(Int((quota.fraction * 100).rounded())) % belegt"]
    }

    private var summary: String {
        guard model.loadedOnce else { return "lädt …" }
        return "\(model.sendLinks.filter { !$0.expired }.count) Links · \(model.inbox.count) empfangen"
    }

    // MARK: Hauptaktion

    private var primaryAction: some View {
        HStack(spacing: tokens.spacing.s) {
            if mode == .send {
                Menu {
                    Picker("Aufbewahrung", selection: $retentionDays) {
                        ForEach(FilesharingModel.retentionChoices, id: \.days) { Text($0.label).tag($0.days) }
                    }
                } label: {
                    Label(retentionLabel, systemImage: "clock")
                        .labelStyle(.iconOnly)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
                .accessibilityLabel("Aufbewahrung: \(retentionLabel)")
                Button {
                    showImporter = true
                } label: {
                    Label("Datei senden", systemImage: "arrow.up.doc").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
            } else {
                Button {
                    showReceiveSheet = true
                } label: {
                    Label("Empfangslink erstellen", systemImage: "tray.and.arrow.down").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
            }
        }
    }

    private var retentionLabel: String {
        FilesharingModel.retentionChoices.first { $0.days == retentionDays }?.label ?? "7 Tage"
    }

    // MARK: Senden

    @ViewBuilder
    private var sendSection: some View {
        if let quota = model.quota {
            quotaCard(quota)
        }
        if !model.uploads.isEmpty {
            Kicker("Uploads")
            ForEach(model.uploads) { upload in UploadCard(upload: upload, share: { shareItem = ShareItem(text: $0) },
                                                         dismiss: { model.dismissUpload(upload) }) }
        }
        Kicker("Download-Links · \(model.sendLinks.count) · Aufbewahrung \(retentionLabel)")
        if !model.loadedOnce {
            ProgressView().frame(maxWidth: .infinity)
        } else if model.sendLinks.isEmpty {
            emptyCard("Noch keine Links. „Datei senden“ lädt eine Datei hoch und erzeugt einen Link.")
        } else {
            SurfaceCard(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(model.sendLinks) { link in
                        LinkRow(symbol: "doc", title: link.filename,
                                detail: "\(Format.bytes(link.sizeBytes)) · \(Format.downloads(link.downloadCount, max: link.maxDownloads)) · \(Format.expiry(link.expiresAt, expired: link.expired))",
                                dimmed: link.expired,
                                share: { shareItem = ShareItem(text: link.url) },
                                delete: { pendingDelete = PendingDelete(title: "Link für „\(link.filename)“ löschen? Die Datei wird entfernt.") { await model.delete(link) } })
                        divider
                    }
                }
            }
        }
    }

    // MARK: Postfach

    @ViewBuilder
    private var inboxSection: some View {
        Kicker("Postfach · \(model.inbox.count)")
        if model.inbox.isEmpty {
            emptyCard("Noch nichts empfangen.")
        } else {
            SurfaceCard(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(model.inbox) { file in
                        LinkRow(symbol: "tray.full", title: file.filename,
                                detail: "\(Format.bytes(file.sizeBytes)) · \(file.label ?? "ohne Bezeichnung") · \(Format.date(file.uploadedAt))",
                                dimmed: file.expired,
                                share: {
                                    Task {
                                        if let url = await model.download(file) { shareItem = ShareItem(file: url) }
                                    }
                                },
                                shareSymbol: "arrow.down.circle",
                                delete: { pendingDelete = PendingDelete(title: "„\(file.filename)“ löschen?") { await model.delete(file) } })
                        divider
                    }
                }
            }
        }
    }

    // MARK: Empfangen

    @ViewBuilder
    private var receiveSection: some View {
        Kicker("Empfangslinks · \(model.receiveLinks.count)")
        if model.receiveLinks.isEmpty {
            emptyCard("Noch keine Empfangslinks. Wer den Link hat, kann dir Dateien hochladen.")
        } else {
            SurfaceCard(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(model.receiveLinks) { link in
                        LinkRow(symbol: "link", title: link.label ?? "Empfangslink",
                                detail: "\(link.useCount)/\(link.maxUses) Uploads · bis \(Format.bytes(link.maxSizeBytes)) · \(Format.expiry(link.expiresAt, expired: link.expired))",
                                dimmed: link.expired,
                                share: { shareItem = ShareItem(text: link.url) },
                                delete: { pendingDelete = PendingDelete(title: "Empfangslink löschen?") { await model.delete(link) } })
                        divider
                    }
                }
            }
        }
    }

    // MARK: Bausteine

    private var divider: some View {
        Rectangle().fill(tokens.palette.surfaceLine.opacity(0.6)).frame(height: 0.5)
    }

    /// Belegung laut `GET /filesharing/api/quota` (Design 5.6).
    private func quotaCard(_ quota: FilesharingAPI.Quota) -> some View {
        SurfaceCard(padding: tokens.spacing.m) {
            VStack(alignment: .leading, spacing: tokens.spacing.xs) {
                HStack {
                    Kicker("Speicher")
                    Spacer()
                    Text("\(Format.bytes(quota.usedBytes + quota.reservedBytes)) von \(Format.bytes(quota.limitBytes))")
                        .font(tokens.typography.meta)
                        .foregroundStyle(tokens.palette.text)
                        .monospacedDigit()
                }
                ProgressView(value: quota.fraction)
                    .tint(quota.fraction > 0.9 ? tokens.palette.coral : tokens.palette.cyan)
                Text("frei auf dem Datenträger \(Format.bytes(quota.diskFreeBytes)) · max. \(Format.bytes(quota.maxFileBytes))/Datei"
                     + (quota.reservedBytes > 0 ? " · \(Format.bytes(quota.reservedBytes)) für laufende Uploads reserviert" : ""))
                    .font(tokens.typography.meta)
                    .foregroundStyle(tokens.palette.textMuted)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func emptyCard(_ text: String) -> some View {
        SurfaceCard {
            Text(text).font(tokens.typography.caption).foregroundStyle(tokens.palette.textMuted)
        }
    }

    private func errorCard(_ text: String) -> some View {
        SurfaceCard(padding: tokens.spacing.m) {
            Label(text, systemImage: "exclamationmark.triangle.fill")
                .font(tokens.typography.caption)
                .foregroundStyle(tokens.palette.coral)
        }
    }
}

private struct PendingDelete {
    let title: String
    let action: () async -> Void
}

struct ShareItem: Identifiable {
    let id = UUID()
    let payload: Any

    init(text: String) { payload = URL(string: text) ?? text }
    init(file: URL) { payload = file }
}

/// Zeile mit Symbol, Titel, Detail in Mono, Teilen- und Löschen-Knopf.
private struct LinkRow: View {
    @Environment(\.designTokens) private var tokens
    let symbol: String
    let title: String
    let detail: String
    var dimmed = false
    let share: () -> Void
    var shareSymbol = "square.and.arrow.up"
    let delete: () -> Void

    var body: some View {
        HStack(spacing: tokens.spacing.m) {
            Image(systemName: symbol)
                .foregroundStyle(tokens.palette.cyan)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: tokens.spacing.xxs) {
                Text(title)
                    .font(tokens.typography.rowTitle)
                    .foregroundStyle(tokens.palette.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(detail)
                    .font(tokens.typography.meta)
                    .foregroundStyle(tokens.palette.textMuted)
                    .lineLimit(2)
            }
            Spacer(minLength: tokens.spacing.s)
            Button(action: share) { Image(systemName: shareSymbol) }
                .buttonStyle(.glass)
                .accessibilityLabel(shareSymbol == "square.and.arrow.up" ? "Teilen" : "Herunterladen")
            Button(role: .destructive, action: delete) { Image(systemName: "trash") }
                .buttonStyle(.glass)
                .tint(tokens.palette.coral)
                .accessibilityLabel("Löschen")
        }
        .padding(.horizontal, tokens.spacing.l)
        .padding(.vertical, tokens.spacing.m)
        .opacity(dimmed ? 0.5 : 1)
    }
}

/// Upload-Fortschritt mit Ring (Cyan auf 8 % Weiß) und Ergebnis-Link.
private struct UploadCard: View {
    @Environment(\.designTokens) private var tokens
    let upload: FilesharingModel.Upload
    let share: (String) -> Void
    let dismiss: () -> Void

    var body: some View {
        SurfaceCard(padding: tokens.spacing.m) {
            HStack(spacing: tokens.spacing.m) {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.08), lineWidth: 4)
                    Circle()
                        .trim(from: 0, to: upload.progress)
                        .stroke(ringColor, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(tokens.motion.ring, value: upload.progress)
                }
                .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: tokens.spacing.xxs) {
                    Text(upload.filename)
                        .font(tokens.typography.rowTitle)
                        .foregroundStyle(tokens.palette.text)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(status)
                        .font(tokens.typography.meta)
                        .foregroundStyle(statusColor)
                        .lineLimit(2)
                }
                Spacer()
                switch upload.phase {
                case .running:
                    EmptyView()
                case .done(let url):
                    Button { share(url) } label: { Image(systemName: "square.and.arrow.up") }
                        .buttonStyle(.glassProminent)
                        .accessibilityLabel("Link teilen")
                    Button(action: dismiss) { Image(systemName: "xmark") }
                        .buttonStyle(.glass)
                        .accessibilityLabel("Ausblenden")
                case .failed:
                    Button(action: dismiss) { Image(systemName: "xmark") }
                        .buttonStyle(.glass)
                        .accessibilityLabel("Ausblenden")
                }
            }
        }
    }

    private var ringColor: Color {
        if case .failed = upload.phase { return tokens.palette.coral }
        return tokens.palette.cyan
    }

    private var status: String {
        switch upload.phase {
        case .running: "\(Format.bytes(upload.sentBytes)) / \(Format.bytes(upload.size)) · \(Int(upload.progress * 100)) %"
        case .done: "fertig · Link erstellt"
        case .failed(let message): message
        }
    }

    private var statusColor: Color {
        switch upload.phase {
        case .running: tokens.palette.textSecondary
        case .done: tokens.palette.mint
        case .failed: tokens.palette.coral
        }
    }
}

/// Neuer Empfangslink: Bezeichnung, Gültigkeit, erlaubte Uploads.
private struct ReceiveLinkSheet: View {
    let model: FilesharingModel
    let created: (String) -> Void
    @State private var label = ""
    @State private var days: Double = 7
    @State private var maxUses = 10
    @State private var isWorking = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField("Bezeichnung (optional)", text: $label)
                Picker("Gültig", selection: $days) {
                    ForEach(FilesharingModel.retentionChoices, id: \.days) { Text($0.label).tag($0.days) }
                }
                Stepper("Uploads: \(maxUses)", value: $maxUses, in: 1...100)
            }
            .navigationTitle("Empfangslink")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Erstellen", systemImage: "checkmark") {
                        isWorking = true
                        Task {
                            let url = await model.createReceiveLink(label: label, days: days, maxUses: maxUses)
                            isWorking = false
                            dismiss()
                            if let url { created(url) }
                        }
                    }
                    .disabled(isWorking)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif
