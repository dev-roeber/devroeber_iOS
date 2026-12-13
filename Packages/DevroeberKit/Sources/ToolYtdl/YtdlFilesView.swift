#if canImport(SwiftUI)
import SwiftUI
import Observation
import Core
import DesignSystem

/// Datei-Browser von ytdl (Design 4.3): Wurzeln, Ordner, Dateien laden und teilen.
@MainActor
@Observable
final class YtdlFilesModel {
    private(set) var roots: [YtdlFilesAPI.Root] = []
    private(set) var listing: YtdlFilesAPI.Listing?
    private(set) var loading = false
    private(set) var downloading: String?
    var errorText: String?
    let api: APIClient

    init(api: APIClient) {
        self.api = api
    }

    func loadRoots() async {
        loading = true
        defer { loading = false }
        do {
            roots = try await api.send(YtdlFilesAPI.roots).roots.filter { $0.exists != false }
        } catch {
            errorText = error.localizedDescription
        }
    }

    func load(root: String, path: String) async {
        loading = true
        defer { loading = false }
        do {
            listing = try await api.send(YtdlFilesAPI.list(root: root, path: path))
        } catch {
            errorText = error.localizedDescription
        }
    }

    /// Lädt die Datei gestreamt in einen temporären Ordner (große Videos nicht in den Speicher).
    func download(root: String, item: YtdlFilesAPI.Item) async -> URL? {
        downloading = item.id
        defer { downloading = nil }
        do {
            // Sitzung auffrischen, damit das Cookie für URLSession gültig ist.
            _ = try await api.send(HubAPI.me)
            let request = URLRequest(url: api.environment.url(for: YtdlFilesAPI.downloadPath(root: root, path: item.id)))
            let (temp, response) = try await URLSession.shared.download(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                errorText = "Download fehlgeschlagen (HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0))."
                return nil
            }
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let target = folder.appendingPathComponent(item.name)
            try FileManager.default.moveItem(at: temp, to: target)
            return target
        } catch {
            errorText = error.localizedDescription
            return nil
        }
    }
}

/// Wurzeln (StorageBox, Downloads, Uploads) mit Belegung.
struct YtdlFilesView: View {
    @State private var model: YtdlFilesModel
    @Environment(\.designTokens) private var tokens

    init(api: APIClient) {
        _model = State(initialValue: YtdlFilesModel(api: api))
    }

    var body: some View {
        List {
            if let error = model.errorText {
                Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(tokens.palette.coral)
            }
            Section("Speicherorte") {
                ForEach(model.roots) { root in
                    NavigationLink {
                        YtdlFolderView(model: model, root: root.id, path: "", title: root.label)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(root.label).font(tokens.typography.rowTitle)
                            if let free = root.free {
                                Text("\(YtdlFiles.bytes(free)) frei" + (root.total.map { " von \(YtdlFiles.bytes($0))" } ?? ""))
                                    .font(tokens.typography.meta)
                                    .foregroundStyle(tokens.palette.textSecondary)
                            }
                        }
                    }
                }
                if model.roots.isEmpty && !model.loading {
                    Text("keine Daten").foregroundStyle(tokens.palette.textMuted)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(SchaltwerkBackground().ignoresSafeArea())
        .overlay { if model.loading && model.roots.isEmpty { ProgressView() } }
        .navigationTitle("Dateien")
        .toolbarTitleDisplayMode(.inline)
        .task { await model.loadRoots() }
        .refreshable { await model.loadRoots() }
    }
}

/// Ein Ordner: Unterordner und Dateien, neueste zuerst.
struct YtdlFolderView: View {
    let model: YtdlFilesModel
    let root: String
    let path: String
    let title: String
    @State private var listing: YtdlFilesAPI.Listing?
    @State private var shareFile: SharedFile?
    @Environment(\.designTokens) private var tokens

    var body: some View {
        List {
            if let listing {
                Section {
                    ForEach(listing.items) { item in
                        if item.isFolder {
                            NavigationLink {
                                YtdlFolderView(model: model, root: root, path: item.id, title: item.name)
                            } label: { row(item) }
                        } else {
                            Button {
                                Task { if let url = await model.download(root: root, item: item) { shareFile = SharedFile(url: url) } }
                            } label: { row(item) }
                            .buttonStyle(.plain)
                        }
                    }
                } footer: {
                    if let free = listing.free {
                        Text("\(listing.total ?? listing.items.count) Objekte · \(YtdlFiles.bytes(free)) frei")
                    }
                }
                if listing.items.isEmpty {
                    Text("Ordner ist leer.").foregroundStyle(tokens.palette.textMuted)
                }
            } else if let error = model.errorText {
                Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(tokens.palette.coral)
            }
        }
        .scrollContentBackground(.hidden)
        .background(SchaltwerkBackground().ignoresSafeArea())
        .overlay { if listing == nil && model.errorText == nil { ProgressView() } }
        .navigationTitle(title)
        .toolbarTitleDisplayMode(.inline)
        .task { await reload() }
        .refreshable { await reload() }
        .sheet(item: $shareFile) { file in
            ActivitySheet(items: [file.url]).presentationDetents([.medium, .large])
        }
    }

    private func reload() async {
        await model.load(root: root, path: path)
        listing = model.listing
    }

    private func row(_ item: YtdlFilesAPI.Item) -> some View {
        HStack(spacing: tokens.spacing.m) {
            Image(systemName: item.isFolder ? "folder" : YtdlFiles.symbol(item.mime))
                .foregroundStyle(item.isFolder ? tokens.palette.gold : tokens.palette.cyan)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(tokens.typography.rowTitle).lineLimit(1)
                Text([item.size.map(YtdlFiles.bytes), item.modified.map(YtdlFiles.date)].compactMap { $0 }.joined(separator: " · "))
                    .font(tokens.typography.meta)
                    .foregroundStyle(tokens.palette.textSecondary)
            }
            Spacer()
            if model.downloading == item.id { ProgressView() }
        }
        .contentShape(Rectangle())
    }
}

enum YtdlFiles {
    static func bytes(_ value: Double) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(value), countStyle: .file)
    }

    static func date(_ seconds: Double) -> String {
        Date(timeIntervalSince1970: seconds).formatted(date: .abbreviated, time: .shortened)
    }

    static func symbol(_ mime: String?) -> String {
        guard let mime else { return "doc" }
        if mime.hasPrefix("video") { return "film" }
        if mime.hasPrefix("audio") { return "waveform" }
        if mime.hasPrefix("image") { return "photo" }
        return "doc"
    }
}
#endif
