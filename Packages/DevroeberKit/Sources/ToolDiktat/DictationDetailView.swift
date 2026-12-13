#if canImport(SwiftUI) && os(iOS)
import SwiftUI
import UIKit
import DesignSystem
import WebTools

/// Detail eines Diktats: Titel/Text bearbeiten, Roh/KI-Fassung, KI-Aufräumen (Server),
/// Zusammenfassung auf dem Gerät, Export, Vault (nur Admin), Sprecher umbenennen, Löschen.
struct DictationDetailView: View {
    let id: String
    let model: DiktatModel
    @State private var dictation: DiktatAPI.Dictation?
    @State private var title = ""
    @State private var text = ""
    @State private var showClean = false
    @State private var busy: String?
    @State private var shareFile: ExportFile?
    @State private var showDigest = false
    @State private var confirmDelete = false
    @State private var speakerNames: [String: String] = [:]
    @State private var notice: String?
    @Environment(\.designTokens) private var tokens
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: tokens.spacing.l) {
                    if let dictation {
                        content(dictation)
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
                .padding(tokens.spacing.page)
            }
            .background(SchaltwerkBackground().ignoresSafeArea())
            .navigationTitle("Diktat")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Schließen", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sichern") { Task { await save() } }
                        .disabled(!isDirty || busy != nil)
                }
                if dictation != nil {
                    ToolbarItem(placement: .bottomBar) { actionsMenu }
                }
            }
            .task { await load() }
            .sheet(item: $shareFile) { file in
                ActivitySheet(items: [file.url]).presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showDigest) { DigestSheet(text: text) }
            .confirmationDialog("Diktat löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    Task {
                        await model.delete(dictation: id)
                        dismiss()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func content(_ d: DiktatAPI.Dictation) -> some View {
        TextField("Titel", text: $title)
            .font(tokens.typography.pageTitle)
            .foregroundStyle(tokens.palette.text)
        Text(meta(d)).font(tokens.typography.meta).foregroundStyle(tokens.palette.textMuted)
        if d.textClean != nil {
            Picker("Fassung", selection: $showClean) {
                Text("Original").tag(false)
                Text("KI-Fassung").tag(true)
            }
            .pickerStyle(.segmented)
            .onChange(of: showClean) { _, clean in text = (clean ? d.textClean : d.textRaw) ?? "" }
        }
        if let busy {
            HStack(spacing: tokens.spacing.s) {
                ProgressView()
                Text(busy).font(tokens.typography.caption).foregroundStyle(tokens.palette.textSecondary)
            }
        }
        if let notice {
            Text(notice).font(tokens.typography.caption).foregroundStyle(tokens.palette.mint)
        }
        if let error = model.errorText {
            Text(error).font(tokens.typography.caption).foregroundStyle(tokens.palette.coral)
        }
        SurfaceCard {
            TextEditor(text: $text)
                .font(tokens.typography.body)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 260)
        }
        if !d.speakers.isEmpty {
            Kicker("Sprecher")
            SurfaceCard {
                VStack(alignment: .leading, spacing: tokens.spacing.s) {
                    ForEach(d.speakers.keys.sorted(), id: \.self) { key in
                        TextField(d.speakers[key] ?? key, text: Binding(
                            get: { speakerNames[key] ?? d.speakers[key] ?? "" },
                            set: { speakerNames[key] = $0 }))
                    }
                    Button("Namen übernehmen") { Task { await renameSpeakers() } }
                        .buttonStyle(.glass)
                        .disabled(busy != nil)
                }
                .font(tokens.typography.caption)
            }
        }
    }

    private var actionsMenu: some View {
        HStack {
            Menu {
                ForEach(DiktatAPI.CleanStyle.allCases) { style in
                    Button(style.label) { Task { await clean(style) } }
                }
            } label: { Label("KI-Aufräumen", systemImage: "wand.and.sparkles") }
            Button { showDigest = true } label: { Label("Zusammenfassen", systemImage: "sparkles") }
            Menu {
                Button("Markdown (.md)") { Task { await export(markdown: true) } }
                Button("Text (.txt)") { Task { await export(markdown: false) } }
                if model.isAdmin {
                    Button("In den Vault (Inbox)") { Task { await vault() } }
                }
                Divider()
                Button("Löschen", role: .destructive) { confirmDelete = true }
            } label: { Label("Mehr", systemImage: "ellipsis.circle") }
        }
        .disabled(busy != nil)
    }

    private var isDirty: Bool {
        guard let d = dictation else { return false }
        let original = (showClean ? d.textClean : d.textRaw) ?? ""
        return title != (d.title ?? "") || text != original
    }

    private func meta(_ d: DiktatAPI.Dictation) -> String {
        var parts = [Date(timeIntervalSince1970: d.created).formatted(date: .abbreviated, time: .shortened)]
        if let s = d.durationS, s > 0 { parts.append(DiktatView.clock(s)) }
        if let source = d.source { parts.append(source == "live" ? "live" : "Upload") }
        if let backend = d.backend { parts.append(backend) }
        if let vault = d.vaultPath { parts.append("Vault: \(vault)") }
        return parts.joined(separator: " · ")
    }

    private func apply(_ d: DiktatAPI.Dictation?) {
        guard let d else { return }
        dictation = d
        title = d.title ?? ""
        if showClean && d.textClean == nil { showClean = false }
        text = (showClean ? d.textClean : d.textRaw) ?? ""
    }

    private func load() async {
        model.errorText = nil
        apply(await model.load(id))
    }

    private func save() async {
        guard let d = dictation else { return }
        busy = "Sichern …"
        let changedText = text != ((showClean ? d.textClean : d.textRaw) ?? "")
        apply(await model.save(id, title: title != (d.title ?? "") ? title : nil,
                               raw: changedText && !showClean ? text : nil,
                               clean: changedText && showClean ? text : nil))
        busy = nil
        notice = "Gesichert."
    }

    private func clean(_ style: DiktatAPI.CleanStyle) async {
        busy = "KI-Aufräumen (\(style.label)) läuft auf dem Server …"
        let result = await model.clean(id, style: style)
        busy = nil
        if result != nil { showClean = true }
        apply(result)
    }

    private func vault() async {
        busy = "Speichere im Vault …"
        let result = await model.toVault(id, clean: showClean)
        busy = nil
        apply(result)
        if let path = result?.vaultPath { notice = "Im Vault gespeichert: \(path)" }
    }

    private func renameSpeakers() async {
        guard !speakerNames.isEmpty else { return }
        busy = "Sprecher umbenennen …"
        apply(await model.renameSpeakers(id, names: speakerNames))
        speakerNames = [:]
        busy = nil
    }

    private func export(markdown: Bool) async {
        guard let d = dictation else { return }
        if let url = await model.export(d, markdown: markdown, clean: showClean) { shareFile = ExportFile(url: url) }
    }
}

private struct ExportFile: Identifiable {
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
#endif
