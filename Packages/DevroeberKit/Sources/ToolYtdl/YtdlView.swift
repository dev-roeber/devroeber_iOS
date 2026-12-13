#if canImport(SwiftUI)
import SwiftUI
import UIKit
import Core
import ToolKit
import DesignSystem
import ToolChrome

/// Native ytdl-Seite (J2): Link laden (Audio/Video), Läufe mit Live-Fortschritt, fertige Dateien teilen.
struct YtdlView: View {
    let descriptor: ToolDescriptor
    let context: ToolContext
    @State private var model: YtdlModel
    @State private var url = ""
    @State private var mode: YtdlAPI.Mode = .video
    @State private var quality: String?
    @State private var playlist = false
    @State private var isStarting = false
    @State private var shareFile: SharedFile?
    @State private var cookieSummary: String?
    @FocusState private var urlFocused: Bool
    @Environment(\.designTokens) private var tokens
    @Environment(\.scenePhase) private var scenePhase

    init(descriptor: ToolDescriptor, context: ToolContext) {
        self.descriptor = descriptor
        self.context = context
        _model = State(initialValue: YtdlModel(api: context.api))
    }

    var body: some View {
        ToolPage(descriptor: descriptor, context: context, taglines: taglines,
                 telemetryNote: model.isLive ? "WS live" : "abgefragt") {
                newJobCard
                if let error = model.errorText {
                    SurfaceCard(padding: tokens.spacing.m) {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(tokens.typography.caption)
                            .foregroundStyle(tokens.palette.coral)
                    }
                }
                Kicker("Läufe · \(model.runs.count)")
                if !model.loadedOnce {
                    ProgressView().frame(maxWidth: .infinity)
                } else if model.runs.isEmpty {
                    SurfaceCard {
                        Text("Noch keine Läufe.").font(tokens.typography.caption).foregroundStyle(tokens.palette.textMuted)
                    }
                } else {
                    ForEach(model.runs.prefix(30)) { run in
                        RunCard(run: run,
                                stop: { Task { await model.stop(run) } },
                                download: { job in
                                    Task {
                                        if let file = await model.download(run: run, job: job) { shareFile = SharedFile(url: file) }
                                    }
                                })
                    }
                }
        } actions: {
            NavigationLink {
                YtdlFilesView(api: context.api)
            } label: {
                Label("Dateien", systemImage: "folder").labelStyle(.titleOnly)
            }
            .buttonStyle(.glass)
            Button(action: start) {
                Group {
                    if isStarting { ProgressView() } else { Label("Herunterladen", systemImage: "arrow.down.circle") }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .disabled(isStarting || url.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .refreshable { await model.reload() }
        .task {
            await model.reload()
            model.startLive()
            await loadCookieStatus()
        }
        .onDisappear { model.stopLive() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.startLive() } else { model.stopLive() }
        }
        .sheet(item: $shareFile) { file in
            ActivitySheet(items: [file.url]).presentationDetents([.medium, .large])
        }
    }

    /// Kurzangaben laut Design 4.1: aktive Läufe, Live-Verbindung.
    private var taglines: [String] {
        guard model.loadedOnce else { return [] }
        let active = model.runs.filter(\.isActive).count
        return ["\(active) läuft", "\(model.runs.count) Läufe", model.isLive ? "WS live" : "abgefragt"]
            + (cookieSummary.map { [$0] } ?? [])
    }

    /// Cookie-Status laut Design 4.1 („Cookies ok“); nur Admins bekommen ihn vom Dienst.
    private func loadCookieStatus() async {
        guard let status = try? await context.api.send(YtdlFilesAPI.cookieStatus) else { return }
        guard status.platforms.values.contains(where: { $0.expiresOn != nil }) else { return }
        let expired = status.platforms.filter { YtdlFilesAPI.isExpired($0.value.expiresOn) == true }.map(\.key).sorted()
        cookieSummary = expired.isEmpty ? "Cookies ok" : "Cookies abgelaufen: " + expired.joined(separator: ", ")
    }

    private var newJobCard: some View {
        SurfaceCard {
            VStack(alignment: .leading, spacing: tokens.spacing.m) {
                HStack(spacing: tokens.spacing.s) {
                    TextField("Link (YouTube, …)", text: $url)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($urlFocused)
                        .font(tokens.typography.body)
                    Button {
                        if let pasted = UIPasteboard.general.url?.absoluteString ?? UIPasteboard.general.string {
                            url = pasted
                        }
                    } label: { Image(systemName: "doc.on.clipboard") }
                    .buttonStyle(.glass)
                    .accessibilityLabel("Einfügen")
                }
                Picker("Art", selection: $mode) {
                    ForEach(YtdlAPI.Mode.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .onChange(of: mode) { quality = nil }
                HStack {
                    Picker("Qualität", selection: $quality) {
                        ForEach(mode.qualities, id: \.label) { Text($0.label).tag($0.value) }
                    }
                    Spacer()
                    Toggle("Playlist", isOn: $playlist).fixedSize()
                }
                .font(tokens.typography.caption)
            }
        }
    }

    private func start() {
        isStarting = true
        urlFocused = false
        Task {
            if await model.start(url: url, mode: mode, quality: quality, playlist: playlist) { url = "" }
            isStarting = false
        }
    }
}

private struct RunCard: View {
    @Environment(\.designTokens) private var tokens
    let run: YtdlRun
    let stop: () -> Void
    let download: (YtdlRun.Job) -> Void

    var body: some View {
        SurfaceCard(padding: tokens.spacing.m) {
            VStack(alignment: .leading, spacing: tokens.spacing.s) {
                HStack(spacing: tokens.spacing.s) {
                    Image(systemName: run.mode == "mp3" ? "music.note" : "film")
                        .foregroundStyle(tokens.palette.cyan)
                    Text(run.url)
                        .font(tokens.typography.meta)
                        .foregroundStyle(tokens.palette.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Text("\(run.doneCount)/\(run.totalCount)")
                        .font(tokens.typography.metric)
                        .foregroundStyle(run.isActive ? tokens.palette.cyan : tokens.palette.mint)
                        .monospacedDigit()
                    if run.isActive {
                        Button(role: .destructive, action: stop) { Image(systemName: "stop.fill") }
                            .buttonStyle(.glass)
                            .tint(tokens.palette.coral)
                            .accessibilityLabel("Lauf stoppen")
                    }
                }
                if let counts = run.summarizedCounts {
                    Text(counts.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: " · "))
                        .font(tokens.typography.meta)
                        .foregroundStyle(tokens.palette.textMuted)
                } else {
                    ForEach(run.jobs.prefix(20)) { job in JobRow(job: job, download: { download(job) }) }
                    if run.jobs.count > 20 {
                        Text("+ \(run.jobs.count - 20) weitere")
                            .font(tokens.typography.meta)
                            .foregroundStyle(tokens.palette.textMuted)
                    }
                }
            }
        }
    }
}

private struct JobRow: View {
    @Environment(\.designTokens) private var tokens
    let job: YtdlRun.Job
    let download: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: tokens.spacing.xs) {
            HStack(spacing: tokens.spacing.s) {
                StatusDot(level)
                Text(job.title ?? job.id)
                    .font(tokens.typography.caption)
                    .foregroundStyle(tokens.palette.text)
                    .lineLimit(1)
                Spacer()
                Text(detail)
                    .font(tokens.typography.meta)
                    .foregroundStyle(tokens.palette.textMuted)
                    .monospacedDigit()
                if job.canDownload {
                    Button(action: download) { Image(systemName: "square.and.arrow.down") }
                        .buttonStyle(.glass)
                        .accessibilityLabel("Datei laden")
                }
            }
            if job.isActive, let percent = job.percent {
                ProgressView(value: min(max(percent / 100, 0), 1))
                    .tint(tokens.palette.cyan)
            }
            if let error = job.error, job.isFailed {
                Text(error).font(tokens.typography.meta).foregroundStyle(tokens.palette.coral).lineLimit(2)
            }
        }
    }

    private var level: StatusLevel {
        if job.isFailed { return .offline }
        if job.isActive { return .degraded }
        if job.isDone { return .online }
        return .unknown
    }

    private var detail: String {
        if job.isActive {
            let parts = [job.percent.map { "\(Int($0)) %" }, job.speed, job.eta.map { "ETA \($0)" }].compactMap { $0 }
            return parts.isEmpty ? job.status : parts.joined(separator: " · ")
        }
        switch job.status {
        case "completed": return "fertig"
        case "present": return "schon vorhanden"
        case "failed": return "Fehler"
        case "cancelled": return "abgebrochen"
        default: return job.status
        }
    }
}

struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL
}

struct ActivitySheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Natives ytdl statt Web-Oberfläche.
public struct YtdlToolFactory: ToolModuleFactory {
    public let name = "ytdl"
    public init() {}
    public func canHandle(_ descriptor: ToolDescriptor) -> Bool { descriptor.id == "ytdl" }
    public func makeModule(for descriptor: ToolDescriptor) -> any ToolModule { YtdlModule(descriptor: descriptor) }
}

struct YtdlModule: ToolModule {
    let descriptor: ToolDescriptor
    @MainActor func makeRootView(context: ToolContext) -> AnyView {
        AnyView(YtdlView(descriptor: descriptor, context: context))
    }
}
#endif
