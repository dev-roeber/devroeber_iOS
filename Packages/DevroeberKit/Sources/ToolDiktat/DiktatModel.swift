import Foundation
import Observation
import Core

/// Zustand des nativen Diktat-Moduls: Verlauf, Upload-Aufträge, Detail-Aktionen.
/// Aufträge haben keinen Push-Kanal; solange einer läuft, wird alle 2 s abgefragt.
@MainActor
@Observable
public final class DiktatModel {
    public private(set) var status: DiktatAPI.Status?
    public private(set) var jobs: [DiktatAPI.Job] = []
    public private(set) var dictations: [DiktatAPI.DictationSummary] = []
    public private(set) var loadedOnce = false
    public private(set) var isUploading = false
    public var query = ""
    public var errorText: String?

    let api: APIClient
    @ObservationIgnored private var pollTask: Task<Void, Never>?

    public init(api: APIClient) {
        self.api = api
    }

    public var isAdmin: Bool { status?.isAdmin == true }
    public var visibleJobs: [DiktatAPI.Job] { jobs.filter { !$0.isDone } }

    public func reload() async {
        do {
            async let jobList = api.send(DiktatAPI.jobs)
            async let list = api.send(DiktatAPI.dictations(query: query))
            jobs = try await jobList.jobs
            dictations = try await list.dictations
            errorText = nil
        } catch {
            errorText = error.localizedDescription
        }
        if status == nil { status = try? await api.send(DiktatAPI.status) }
        loadedOnce = true
    }

    public func search() async {
        do {
            dictations = try await api.send(DiktatAPI.dictations(query: query)).dictations
        } catch {
            errorText = error.localizedDescription
        }
    }

    public func startPolling() {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                let busy = self?.jobs.contains { $0.isActive } ?? false
                try? await Task.sleep(for: .seconds(busy ? 2 : 15))
                guard let self, !Task.isCancelled else { return }
                await self.reload()
            }
        }
    }

    public func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    /// Lädt eine Audiodatei hoch (multipart, im Speicher; der Dienst erlaubt bis 2 GB).
    public func upload(fileAt url: URL, speakers: String, language: String) async {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        isUploading = true
        defer { isUploading = false }
        do {
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            _ = try await api.send(DiktatAPI.upload(filename: url.lastPathComponent, data: data,
                                                    speakers: speakers, language: language))
            await reload()
        } catch {
            errorText = error.localizedDescription
        }
    }

    public func pause(_ job: DiktatAPI.Job) async { await perform { _ = try await self.api.send(DiktatAPI.pause(job.id)) } }
    public func resume(_ job: DiktatAPI.Job) async { await perform { _ = try await self.api.send(DiktatAPI.resume(job.id)) } }
    public func cancel(_ job: DiktatAPI.Job) async { await perform { _ = try await self.api.send(DiktatAPI.cancel(job.id)) } }
    public func delete(_ job: DiktatAPI.Job) async { await perform { _ = try await self.api.send(DiktatAPI.deleteJob(job.id)) } }

    // MARK: Diktat-Detail

    public func load(_ id: String) async -> DiktatAPI.Dictation? {
        do { return try await api.send(DiktatAPI.dictation(id)) } catch {
            errorText = error.localizedDescription
            return nil
        }
    }

    public func save(_ id: String, title: String?, raw: String?, clean: String?) async -> DiktatAPI.Dictation? {
        await mutate { try await self.api.send(DiktatAPI.patch(id, title: title, raw: raw, clean: clean)) }
    }

    public func clean(_ id: String, style: DiktatAPI.CleanStyle) async -> DiktatAPI.Dictation? {
        await mutate { try await self.api.send(DiktatAPI.clean(id, style: style)) }
    }

    public func toVault(_ id: String, clean: Bool) async -> DiktatAPI.Dictation? {
        await mutate { try await self.api.send(DiktatAPI.vault(id, clean: clean)) }
    }

    public func renameSpeakers(_ id: String, names: [String: String]) async -> DiktatAPI.Dictation? {
        await mutate { try await self.api.send(DiktatAPI.renameSpeakers(id, names: names)) }
    }

    public func delete(dictation id: String) async {
        await perform { _ = try await self.api.send(DiktatAPI.deleteDictation(id)) }
    }

    /// Export als .md/.txt in einen temporären Ordner (Dateiname vom Dienst).
    public func export(_ dictation: DiktatAPI.Dictation, markdown: Bool, clean: Bool) async -> URL? {
        do {
            let (data, response) = try await api.sendRaw(
                Endpoint<DiktatAPI.OK>(.get, DiktatAPI.exportPath(dictation.id, markdown: markdown, clean: clean)))
            guard (200..<300).contains(response.statusCode) else {
                errorText = "Export fehlgeschlagen (HTTP \(response.statusCode))."
                return nil
            }
            let name = Self.filename(from: response) ?? "Diktat.\(markdown ? "md" : "txt")"
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let target = folder.appendingPathComponent(name)
            try data.write(to: target)
            return target
        } catch {
            errorText = error.localizedDescription
            return nil
        }
    }

    static func filename(from response: HTTPURLResponse) -> String? {
        guard let header = response.value(forHTTPHeaderField: "Content-Disposition"),
              let range = header.range(of: "filename=\"") else { return nil }
        return String(header[range.upperBound...].prefix { $0 != "\"" })
    }

    private func mutate(_ action: @escaping () async throws -> DiktatAPI.Dictation) async -> DiktatAPI.Dictation? {
        do {
            let result = try await action()
            await reload()
            return result
        } catch {
            errorText = error.localizedDescription
            return nil
        }
    }

    private func perform(_ action: @escaping () async throws -> Void) async {
        do {
            try await action()
            await reload()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
