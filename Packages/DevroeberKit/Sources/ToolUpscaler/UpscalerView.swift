#if canImport(SwiftUI)
import SwiftUI
import PhotosUI
import UIKit
import UniformTypeIdentifiers
import Core
import ToolKit
import DesignSystem

/// Native Upscaler-Seite (U7): GPU-PC-Zustand, neuer Auftrag aus Fotos/Dateien, Aufträge mit Vorher/Nachher.
struct UpscalerView: View {
    let descriptor: ToolDescriptor
    @State private var model: UpscalerModel
    @State private var options = UpscalerAPI.Options()
    @State private var pickerItem: PhotosPickerItem?
    @State private var showFiles = false
    @State private var shareFile: SharedFile?
    @State private var deleteCandidate: UpscalerAPI.Job?
    @Environment(\.designTokens) private var tokens
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.scenePhase) private var scenePhase

    init(descriptor: ToolDescriptor, context: ToolContext) {
        self.descriptor = descriptor
        _model = State(initialValue: UpscalerModel(api: context.api))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: tokens.spacing.l) {
                PageHeader(kicker: "\(descriptor.part) · upscaler · \(descriptor.wiring?.port ?? "")",
                           title: "Upscaler", subtitle: subtitle)
                GPUCard(gpu: model.gpu, maintenance: model.maintenance, loaded: model.loadedOnce)
                optionsCard
                if let error = model.errorText {
                    SurfaceCard(padding: tokens.spacing.m) {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(tokens.typography.caption)
                            .foregroundStyle(tokens.palette.coral)
                    }
                }
                ForEach(model.uploads) { upload in
                    UploadRow(upload: upload, dismiss: { model.dismiss(upload) })
                }
                Kicker("Aufträge · \(model.jobs.count)")
                if !model.loadedOnce {
                    ProgressView().frame(maxWidth: .infinity)
                } else if model.jobs.isEmpty {
                    SurfaceCard {
                        Text("Noch keine Aufträge. Foto oder Video wählen, um zu starten.")
                            .font(tokens.typography.caption).foregroundStyle(tokens.palette.textMuted)
                    }
                } else {
                    ForEach(model.jobs) { job in
                        JobCard(job: job,
                                before: model.preview(job, after: false),
                                after: model.preview(job, after: true),
                                pause: { Task { await model.pause(job) } },
                                resume: { Task { await model.resume(job) } },
                                delete: { deleteCandidate = job },
                                download: {
                                    Task { if let file = await model.download(job) { shareFile = SharedFile(url: file) } }
                                })
                    }
                }
            }
            .padding(.horizontal, verticalSizeClass == .compact ? tokens.spacing.pageLandscape : tokens.spacing.page)
            .padding(.bottom, 120)
        }
        .background(SchaltwerkBackground().ignoresSafeArea())
        .navigationTitle("Upscaler")
        .toolbarTitleDisplayMode(.inline)
        .refreshable { await model.reload() }
        .task {
            await model.reload()
            model.startLive()
        }
        .onDisappear { model.stopLive() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.startLive() } else { model.stopLive() }
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: tokens.spacing.s) {
                PhotosPicker(selection: $pickerItem, matching: .any(of: [.images, .videos]),
                             preferredItemEncoding: .compatible) {
                    Label("Foto/Video wählen", systemImage: "photo.on.rectangle.angled").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                Button { showFiles = true } label: { Image(systemName: "folder") }
                    .buttonStyle(.glass)
                    .accessibilityLabel("Aus Dateien wählen")
            }
            .controlSize(.large)
            .padding(.horizontal, tokens.spacing.page)
            .padding(.bottom, tokens.spacing.s)
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            pickerItem = nil
            Task {
                do {
                    if let picked = try await item.loadTransferable(type: PickedMedia.self) {
                        await model.submit(fileAt: picked.url, options: options)
                    }
                } catch {
                    model.errorText = "Auswahl konnte nicht geladen werden: \(error.localizedDescription)"
                }
            }
        }
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image, .movie], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            Task { for url in urls { await model.submit(fileAt: url, options: options) } }
        }
        .confirmationDialog("Auftrag löschen?", isPresented: Binding(
            get: { deleteCandidate != nil }, set: { if !$0 { deleteCandidate = nil } }),
            titleVisibility: .visible, presenting: deleteCandidate) { job in
            Button("Löschen", role: .destructive) { Task { await model.delete(job) } }
        } message: { job in
            Text("\(job.filename): Original, Ergebnis und Vorschau werden auf dem Server entfernt.")
        }
        .sheet(item: $shareFile) { file in
            ActivitySheet(items: [file.url]).presentationDetents([.medium, .large])
        }
    }

    private var subtitle: String {
        let active = model.jobs.filter(\.isActive).count
        let pc = model.gpu.map { $0.pcOnline ? "GPU-PC online" : "GPU-PC aus" } ?? "GPU-PC unbekannt"
        return "\(pc) · \(active) aktiv"
    }

    private var optionsCard: some View {
        SurfaceCard {
            VStack(alignment: .leading, spacing: tokens.spacing.m) {
                Kicker("Neuer Auftrag")
                Picker("Faktor", selection: $options.scale) {
                    Text("2×").tag(2)
                    Text("4×").tag(4)
                }
                .pickerStyle(.segmented)
                Picker("Modus", selection: $options.qualityMode) {
                    ForEach(UpscalerAPI.QualityMode.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                HStack {
                    Picker("Modell", selection: $options.model) {
                        ForEach(UpscalerAPI.Model.allCases) { Text($0.label).tag($0) }
                    }
                    Spacer()
                    Toggle("Gesichter", isOn: $options.faceRestore).fixedSize()
                }
                HStack {
                    Picker("Foto-Format", selection: $options.outputFormat) {
                        ForEach(UpscalerAPI.OutputFormat.allCases) { Text($0.label).tag($0) }
                    }
                    Spacer()
                    Picker("Video-Codec", selection: $options.codec) {
                        ForEach(UpscalerAPI.Codec.allCases) { Text($0.label).tag($0) }
                    }
                }
            }
            .font(tokens.typography.caption)
        }
    }
}

/// GPU-PC-Telemetrie (RTX über Tailnet), Werte nur, wenn der Worker sie liefert.
private struct GPUCard: View {
    @Environment(\.designTokens) private var tokens
    let gpu: UpscalerAPI.GPUStatus?
    let maintenance: Bool
    let loaded: Bool

    var body: some View {
        SurfaceCard(padding: tokens.spacing.m) {
            VStack(alignment: .leading, spacing: tokens.spacing.s) {
                HStack(spacing: tokens.spacing.s) {
                    StatusDot(level)
                    Text(gpu?.gpu ?? "GPU-PC")
                        .font(tokens.typography.caption.weight(.semibold))
                        .foregroundStyle(tokens.palette.text)
                        .lineLimit(1)
                    Spacer()
                    if maintenance { Badge("Wartung", tint: tokens.palette.amber) }
                    if gpu?.stale == true, gpu?.pcOnline == true { Badge("veraltet", tint: tokens.palette.textMuted) }
                }
                if let metrics = gpu?.gpuMetrics, gpu?.available == true {
                    HStack(alignment: .top) {
                        Metric(metrics.utilizationPercent.map { "\(Int($0)) %" } ?? "–", label: "Last", color: tokens.palette.cyan)
                        Spacer()
                        Metric(vram(metrics), label: "VRAM")
                        Spacer()
                        Metric(metrics.temperatureC.map { "\(Int($0)) °C" } ?? "–", label: "Temp")
                        Spacer()
                        Metric(metrics.powerW.map { "\(Int($0)) W" } ?? "–", label: "Leistung")
                    }
                } else {
                    Text(loaded ? (gpu?.pcOnline == true ? "Keine GPU-Daten." : "GPU-PC ist aus. Aufträge warten, bis er online ist.")
                                : "Lade …")
                        .font(tokens.typography.meta)
                        .foregroundStyle(tokens.palette.textMuted)
                }
            }
        }
    }

    private var level: StatusLevel {
        guard let gpu else { return .unknown }
        if !gpu.pcOnline { return .offline }
        return gpu.stale == true || maintenance ? .degraded : .online
    }

    private func vram(_ m: UpscalerAPI.GPUMetrics) -> String {
        guard let used = m.memoryUsedMib, let total = m.memoryTotalMib, total > 0 else { return "–" }
        return String(format: "%.1f/%.0f G", used / 1024, total / 1024)
    }
}

private struct UploadRow: View {
    @Environment(\.designTokens) private var tokens
    let upload: UpscalerModel.Upload
    let dismiss: () -> Void

    var body: some View {
        SurfaceCard(padding: tokens.spacing.m) {
            VStack(alignment: .leading, spacing: tokens.spacing.xs) {
                HStack {
                    Image(systemName: "arrow.up.circle").foregroundStyle(tokens.palette.cyan)
                    Text(upload.filename).font(tokens.typography.caption).lineLimit(1)
                    Spacer()
                    switch upload.phase {
                    case .uploading:
                        Text("\(Int(upload.progress * 100)) %").font(tokens.typography.meta).monospacedDigit()
                    case .creating:
                        Text("Auftrag …").font(tokens.typography.meta)
                    case .failed:
                        Button(action: dismiss) { Image(systemName: "xmark") }.buttonStyle(.glass)
                            .accessibilityLabel("Ausblenden")
                    }
                }
                switch upload.phase {
                case .failed(let message):
                    Text(message).font(tokens.typography.meta).foregroundStyle(tokens.palette.coral)
                default:
                    ProgressView(value: upload.progress).tint(tokens.palette.cyan)
                }
            }
        }
    }
}

private struct JobCard: View {
    @Environment(\.designTokens) private var tokens
    let job: UpscalerAPI.Job
    let before: Data?
    let after: Data?
    let pause: () -> Void
    let resume: () -> Void
    let delete: () -> Void
    let download: () -> Void

    var body: some View {
        SurfaceCard(padding: tokens.spacing.m) {
            VStack(alignment: .leading, spacing: tokens.spacing.s) {
                HStack(spacing: tokens.spacing.s) {
                    StatusDot(level)
                    Image(systemName: job.isVideo ? "film" : "photo").foregroundStyle(tokens.palette.cyan)
                    Text(job.filename)
                        .font(tokens.typography.caption.weight(.semibold))
                        .foregroundStyle(tokens.palette.text)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Text(settings).font(tokens.typography.meta).foregroundStyle(tokens.palette.textMuted)
                }
                if before != nil || after != nil {
                    HStack(spacing: tokens.spacing.s) {
                        PreviewTile(data: before, label: "Vorher")
                        PreviewTile(data: after, label: "Nachher")
                    }
                }
                HStack(spacing: tokens.spacing.s) {
                    Text(job.statusLabel)
                        .font(tokens.typography.meta)
                        .foregroundStyle(job.isFailed ? tokens.palette.coral : tokens.palette.textSecondary)
                    Spacer()
                    Text(detail).font(tokens.typography.meta).foregroundStyle(tokens.palette.textMuted).monospacedDigit()
                }
                if job.isActive {
                    ProgressView(value: min(max((job.progress ?? 0) / 100, 0), 1)).tint(tokens.palette.cyan)
                }
                if let error = job.error, job.isFailed {
                    Text(error).font(tokens.typography.meta).foregroundStyle(tokens.palette.coral).lineLimit(3)
                }
                HStack(spacing: tokens.spacing.s) {
                    if job.isActive {
                        Button(action: pause) { Label("Pause", systemImage: "pause.fill") }.buttonStyle(.glass)
                    }
                    if job.isPaused {
                        Button(action: resume) { Label("Neu starten", systemImage: "play.fill") }.buttonStyle(.glass)
                    }
                    if job.canDownload {
                        Button(action: download) { Label("Sichern", systemImage: "square.and.arrow.down") }
                            .buttonStyle(.glassProminent)
                    }
                    Spacer()
                    Button(role: .destructive, action: delete) { Image(systemName: "trash") }
                        .buttonStyle(.glass)
                        .tint(tokens.palette.coral)
                        .accessibilityLabel("Auftrag löschen")
                }
                .font(tokens.typography.caption)
            }
        }
    }

    private var level: StatusLevel {
        if job.isFailed { return .offline }
        if job.isActive || job.isPaused { return .degraded }
        if job.isDone { return .online }
        return .unknown
    }

    private var settings: String {
        var parts = ["\(job.scale ?? 4)×"]
        if job.qualityMode == "fast" { parts.append("schnell") }
        if job.model == "anime" { parts.append("Anime") }
        if job.faceRestore == true { parts.append("Gesichter") }
        return parts.joined(separator: " · ")
    }

    private var detail: String {
        if job.isActive, let t = job.telemetry {
            var parts: [String] = []
            if let p = job.progress { parts.append("\(Int(p)) %") }
            if let done = t.framesDone, let total = t.framesTotal, total > 0 { parts.append("\(Int(done))/\(Int(total)) Fr.") }
            if let fps = t.fps, fps > 0 { parts.append(String(format: "%.1f fps", fps)) }
            if let eta = t.etaSeconds, eta > 0 { parts.append("ETA " + Duration.seconds(eta).formatted(.time(pattern: .minuteSecond))) }
            return parts.joined(separator: " · ")
        }
        if job.isDone {
            var parts: [String] = []
            if let w = job.telemetry?.outputWidth, let h = job.telemetry?.outputHeight { parts.append("\(Int(w))×\(Int(h))") }
            if let size = job.resultSizeBytes { parts.append(ByteCountFormatter.string(fromByteCount: size, countStyle: .file)) }
            if let d = job.durationSeconds { parts.append(Duration.seconds(d).formatted(.time(pattern: .minuteSecond))) }
            return parts.joined(separator: " · ")
        }
        return Date(timeIntervalSince1970: job.created).formatted(date: .abbreviated, time: .shortened)
    }
}

private struct PreviewTile: View {
    @Environment(\.designTokens) private var tokens
    let data: Data?
    let label: String

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: tokens.radius.chip + 3, style: .continuous)
                .fill(tokens.palette.groundDeep)
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "hourglass").foregroundStyle(tokens.palette.textMuted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Text(label)
                .font(tokens.typography.meta.weight(.bold))
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(.black.opacity(0.55), in: Capsule())
                .padding(6)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 120)
        .clipShape(RoundedRectangle(cornerRadius: tokens.radius.chip + 3, style: .continuous))
    }
}

/// Aus der Fotomediathek gewähltes Foto/Video als Datei (Kopie im temporären Ordner).
struct PickedMedia: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .item) { received in
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let target = folder.appendingPathComponent(received.file.lastPathComponent)
            try FileManager.default.copyItem(at: received.file, to: target)
            return PickedMedia(url: target)
        }
    }
}

private struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL
}

private struct ActivitySheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Nativer Upscaler statt Web-Oberfläche.
public struct UpscalerToolFactory: ToolModuleFactory {
    public let name = "upscaler"
    public init() {}
    public func canHandle(_ descriptor: ToolDescriptor) -> Bool { descriptor.id == "upscaler" }
    public func makeModule(for descriptor: ToolDescriptor) -> any ToolModule { UpscalerModule(descriptor: descriptor) }
}

struct UpscalerModule: ToolModule {
    let descriptor: ToolDescriptor
    @MainActor func makeRootView(context: ToolContext) -> AnyView {
        AnyView(UpscalerView(descriptor: descriptor, context: context))
    }
}
#endif
