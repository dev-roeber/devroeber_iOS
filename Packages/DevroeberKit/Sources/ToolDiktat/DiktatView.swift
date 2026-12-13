#if canImport(SwiftUI) && os(iOS)
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import Core
import ToolKit
import DesignSystem
import ToolChrome
import WebTools

/// Native Diktat-Seite (U6): Live-Diktat übers Mikrofon, Audiodatei hochladen, Aufträge, Verlauf mit Suche.
struct DiktatView: View {
    let descriptor: ToolDescriptor
    let context: ToolContext
    @State private var model: DiktatModel
    @State private var live = LiveDictation()
    @State private var language = "de"
    @State private var speakers = false
    @State private var showFiles = false
    @State private var opened: OpenedDictation?
    @State private var vaultNote: String?
    @Environment(\.designTokens) private var tokens
    @Environment(\.scenePhase) private var scenePhase
    private let api: APIClient

    init(descriptor: ToolDescriptor, context: ToolContext) {
        self.descriptor = descriptor
        self.context = context
        self.api = context.api
        _model = State(initialValue: DiktatModel(api: context.api))
    }

    var body: some View {
        ToolPage(descriptor: descriptor, context: context, taglines: taglines, status: pageStatus,
                 telemetryNote: live.phase == .recording ? "WS live" : "\(model.dictations.count) Diktate") {
                liveCard
                if let vaultNote {
                    SurfaceCard(padding: tokens.spacing.m) {
                        Label(vaultNote, systemImage: "checkmark.circle")
                            .font(tokens.typography.caption)
                            .foregroundStyle(tokens.palette.mint)
                    }
                }
                if let error = model.errorText {
                    SurfaceCard(padding: tokens.spacing.m) {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(tokens.typography.caption)
                            .foregroundStyle(tokens.palette.coral)
                    }
                }
                if !model.visibleJobs.isEmpty {
                    Kicker("Aufträge · \(model.visibleJobs.count)")
                    ForEach(model.visibleJobs) { job in
                        JobRow(job: job,
                               pause: { Task { await model.pause(job) } },
                               resume: { Task { await model.resume(job) } },
                               cancel: { Task { await model.cancel(job) } },
                               delete: { Task { await model.delete(job) } })
                    }
                }
                HStack {
                    Kicker("Verlauf · \(model.dictations.count)")
                    Spacer()
                }
                TextField("Suchen", text: $model.query)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.search)
                    .onSubmit { Task { await model.search() } }
                    .onChange(of: model.query) { _, value in if value.isEmpty { Task { await model.search() } } }
                if !model.loadedOnce {
                    ProgressView().frame(maxWidth: .infinity)
                } else if model.dictations.isEmpty {
                    SurfaceCard {
                        Text(model.query.isEmpty ? "Noch keine Diktate." : "Keine Treffer.")
                            .font(tokens.typography.caption).foregroundStyle(tokens.palette.textMuted)
                    }
                } else {
                    ForEach(model.dictations) { item in
                        Button { opened = OpenedDictation(id: item.id) } label: { DictationRow(item: item) }
                            .buttonStyle(.plain)
                    }
                }
        } actions: {
            Button { showFiles = true } label: {
                if model.isUploading { ProgressView() } else { Label("Hochladen", systemImage: "waveform.badge.plus").labelStyle(.titleOnly) }
            }
            .buttonStyle(.glass)
            .disabled(model.isUploading || live.isBusy)
            .accessibilityLabel("Audiodatei hochladen")
            if model.isAdmin, live.phase == .finished, let id = live.dictationID {
                Button {
                    Task {
                        if let saved = await model.toVault(id, clean: false) {
                            vaultNote = saved.vaultPath.map { "Im Vault: \($0)" } ?? "An den Vault übergeben."
                        }
                    }
                } label: {
                    Label("In Obsidian ablegen", systemImage: "tray.and.arrow.down").labelStyle(.titleOnly)
                }
                .buttonStyle(.glass)
            }
            recordButton
        }
        .refreshable { await model.reload() }
        .task {
            await model.reload()
            model.startPolling()
        }
        .onDisappear { model.stopPolling() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.startPolling() } else if !live.isBusy { model.stopPolling() }
        }
        .onChange(of: live.phase) { _, phase in
            if phase == .finished { Task { await model.reload() } }
        }
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.audio, .movie], allowsMultipleSelection: false) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            Task { await model.upload(fileAt: url, speakers: speakers ? "auto" : "off", language: language) }
        }
        .sheet(item: $opened) { item in
            DictationDetailView(id: item.id, model: model)
        }
    }

    /// Kurzangaben laut Design 5.6: Erkennung, Sprecher, Sprache.
    private var taglines: [String] {
        [model.status?.backend.map { "Erkennung \($0)" } ?? "Live-STT",
         speakers ? "Sprecher erkennen" : "1 Sprecher",
         language == "de" ? "Deutsch" : "Englisch"]
    }

    /// Während der Aufnahme zeigt die Pille „nimmt auf“ (Design 5.6).
    private var pageStatus: ToolPageStatus? {
        switch live.phase {
        case .recording: ToolPageStatus(.online, "nimmt auf")
        default: nil
        }
    }

    @ViewBuilder
    private var recordButton: some View {
        switch live.phase {
        case .recording:
            Button { live.stop() } label: {
                Label("Stopp · \(Self.clock(live.elapsed))", systemImage: "stop.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .tint(tokens.palette.coral)
        case .connecting, .finishing:
            Button {} label: { ProgressView().frame(maxWidth: .infinity) }
                .buttonStyle(.glassProminent)
                .disabled(true)
        default:
            Button {
                Task { await live.start(api: api, language: language, speakers: speakers) }
            } label: {
                Label("Live diktieren", systemImage: "mic.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
        }
    }

    private var liveCard: some View {
        SurfaceCard {
            VStack(alignment: .leading, spacing: tokens.spacing.m) {
                HStack {
                    Kicker("Live")
                    Spacer()
                    Picker("Sprache", selection: $language) {
                        Text("Deutsch").tag("de")
                        Text("Englisch").tag("en")
                    }
                    .disabled(live.isBusy)
                    Toggle("Sprecher", isOn: $speakers).fixedSize().disabled(live.isBusy)
                }
                .font(tokens.typography.caption)
                LevelBar(level: live.level, active: live.phase == .recording)
                Group {
                    if live.text.isEmpty {
                        Text(placeholder).foregroundStyle(tokens.palette.textMuted)
                    } else {
                        Text("\(Text(live.committed).foregroundStyle(tokens.palette.text)) \(Text(live.tentative).foregroundStyle(tokens.palette.textMuted))")
                    }
                }
                .font(tokens.typography.body)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                if let status = live.statusText {
                    Text(status).font(tokens.typography.meta).foregroundStyle(tokens.palette.textSecondary)
                }
                if case .failed(let message) = live.phase {
                    Text(message).font(tokens.typography.meta).foregroundStyle(tokens.palette.coral)
                }
                if live.phase == .finished, let id = live.dictationID {
                    HStack {
                        Button("Öffnen") { opened = OpenedDictation(id: id) }.buttonStyle(.glass)
                        Button("Neues Diktat") { live.reset() }.buttonStyle(.glass)
                    }
                    .font(tokens.typography.caption)
                }
                if live.phase == .recording {
                    Button("Verwerfen", role: .destructive) { live.cancel() }
                        .font(tokens.typography.caption)
                        .buttonStyle(.glass)
                        .tint(tokens.palette.coral)
                }
            }
        }
    }

    private var placeholder: String {
        switch live.phase {
        case .connecting: "Verbinde …"
        case .recording: "Sprich jetzt …"
        default: "Tippe auf „Live diktieren“. Der Text erscheint hier, gespeichert wird im Diktat-Dienst."
        }
    }

    static func clock(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
    }
}

private struct OpenedDictation: Identifiable { let id: String }

private struct LevelBar: View {
    @Environment(\.designTokens) private var tokens
    let level: Float
    let active: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(tokens.palette.groundDeep)
                Capsule()
                    .fill(active ? tokens.palette.mint : tokens.palette.textMuted.opacity(0.3))
                    .frame(width: max(4, geo.size.width * CGFloat(active ? level : 0)))
                    .animation(.easeOut(duration: 0.12), value: level)
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

private struct JobRow: View {
    @Environment(\.designTokens) private var tokens
    let job: DiktatAPI.Job
    let pause: () -> Void
    let resume: () -> Void
    let cancel: () -> Void
    let delete: () -> Void

    var body: some View {
        SurfaceCard(padding: tokens.spacing.m) {
            VStack(alignment: .leading, spacing: tokens.spacing.xs) {
                HStack(spacing: tokens.spacing.s) {
                    StatusDot(job.isFailed ? .offline : job.isActive ? .degraded : .unknown)
                    Text(job.filename ?? job.id).font(tokens.typography.caption).lineLimit(1)
                    Spacer()
                    if let done = job.chunksDone, let total = job.chunksTotal, total > 0 {
                        Text("\(done)/\(total)").font(tokens.typography.meta).monospacedDigit()
                    }
                }
                Text(job.statusLabel).font(tokens.typography.meta).foregroundStyle(tokens.palette.textSecondary)
                if job.isActive {
                    ProgressView(value: min(max((job.progress ?? 0) / 100, 0), 1)).tint(tokens.palette.cyan)
                }
                if let error = job.error, job.isFailed {
                    Text(error).font(tokens.typography.meta).foregroundStyle(tokens.palette.coral).lineLimit(3)
                }
                HStack {
                    if job.isActive { Button("Pause", systemImage: "pause.fill", action: pause).buttonStyle(.glass) }
                    if job.resumable == true { Button("Fortsetzen", systemImage: "play.fill", action: resume).buttonStyle(.glass) }
                    if job.isActive || job.isPaused {
                        Button("Abbrechen", systemImage: "xmark", role: .destructive, action: cancel).buttonStyle(.glass)
                    } else {
                        Button("Entfernen", systemImage: "trash", role: .destructive, action: delete).buttonStyle(.glass)
                    }
                }
                .font(tokens.typography.caption)
            }
        }
    }
}

private struct DictationRow: View {
    @Environment(\.designTokens) private var tokens
    let item: DiktatAPI.DictationSummary

    var body: some View {
        SurfaceCard(padding: tokens.spacing.m) {
            VStack(alignment: .leading, spacing: tokens.spacing.xs) {
                HStack(spacing: tokens.spacing.s) {
                    Image(systemName: item.source == "live" ? "mic" : "waveform").foregroundStyle(tokens.palette.cyan)
                    Text(item.title ?? "Diktat")
                        .font(tokens.typography.caption.weight(.semibold))
                        .foregroundStyle(tokens.palette.text)
                        .lineLimit(1)
                    Spacer()
                    if item.vaultPath != nil { Badge("Vault", tint: tokens.palette.gold) }
                    if item.cleanStyle != nil { Badge("KI", tint: tokens.palette.mint) }
                }
                if let preview = item.preview, !preview.isEmpty {
                    Text(preview).font(tokens.typography.meta).foregroundStyle(tokens.palette.textSecondary).lineLimit(2)
                }
                Text(meta).font(tokens.typography.meta).foregroundStyle(tokens.palette.textMuted).monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var meta: String {
        var parts = [Date(timeIntervalSince1970: item.created).formatted(date: .abbreviated, time: .shortened)]
        if let d = item.durationS, d > 0 { parts.append(DiktatView.clock(d)) }
        return parts.joined(separator: " · ")
    }
}

/// Native Diktat-Seite statt Web-Oberfläche.
public struct DiktatToolFactory: ToolModuleFactory {
    public let name = "diktat"
    public init() {}
    public func canHandle(_ descriptor: ToolDescriptor) -> Bool { descriptor.id == "diktat" }
    public func makeModule(for descriptor: ToolDescriptor) -> any ToolModule { DiktatModule(descriptor: descriptor) }
}

struct DiktatModule: ToolModule {
    let descriptor: ToolDescriptor
    @MainActor func makeRootView(context: ToolContext) -> AnyView {
        AnyView(DiktatView(descriptor: descriptor, context: context))
    }
}
#endif
