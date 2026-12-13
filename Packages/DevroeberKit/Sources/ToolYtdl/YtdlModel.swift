import Foundation
import Observation
import Core

/// Zustand des nativen ytdl-Moduls: Läufe, neuer Auftrag, Live-Fortschritt per WebSocket.
@MainActor
@Observable
public final class YtdlModel {
    public private(set) var runs: [YtdlRun] = []
    public private(set) var loadedOnce = false
    public private(set) var isLive = false
    public var errorText: String?

    let api: APIClient
    @ObservationIgnored private var socketTask: URLSessionWebSocketTask?
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private let liveActivity = YtdlLiveActivity()

    public init(api: APIClient) {
        self.api = api
    }

    public func reload() async {
        do {
            let (data, response) = try await api.sendRaw(Endpoint<YtdlAPI.StopResponse>(.get, YtdlAPI.runsPath))
            guard (200..<300).contains(response.statusCode) else {
                errorText = "ytdl antwortet mit HTTP \(response.statusCode)."
                return
            }
            runs = YtdlRun.list(from: data)
            liveActivity.sync(runs)
            errorText = nil
        } catch {
            errorText = error.localizedDescription
        }
        loadedOnce = true
    }

    public func start(url: String, mode: YtdlAPI.Mode, quality: String?, playlist: Bool) async -> Bool {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") else {
            errorText = "Bitte einen Link mit http:// oder https:// eingeben."
            return false
        }
        do {
            _ = try await api.send(YtdlAPI.startJob(url: trimmed, mode: mode, quality: quality, playlist: playlist))
            await reload()
            return true
        } catch {
            errorText = error.localizedDescription
            return false
        }
    }

    public func stop(_ run: YtdlRun) async {
        do {
            _ = try await api.send(YtdlAPI.stop(run.id))
            await reload()
        } catch {
            errorText = error.localizedDescription
        }
    }

    /// Lädt eine fertige Datei in einen temporären Ordner (zum Teilen/Sichern).
    public func download(run: YtdlRun, job: YtdlRun.Job) async -> URL? {
        do {
            let (data, response) = try await api.sendRaw(
                Endpoint<YtdlAPI.StopResponse>(.get, YtdlAPI.downloadPath(runID: run.id, jobID: job.id)))
            guard (200..<300).contains(response.statusCode) else {
                errorText = "Download fehlgeschlagen (HTTP \(response.statusCode))."
                return nil
            }
            let name = Self.filename(from: response) ?? "\(job.title ?? job.id).\(run.mode == "mp3" ? "mp3" : "mp4")"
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
        guard let header = response.value(forHTTPHeaderField: "Content-Disposition") else { return nil }
        if let range = header.range(of: "filename*=utf-8''", options: .caseInsensitive) {
            return String(header[range.upperBound...]).removingPercentEncoding
        }
        if let range = header.range(of: "filename=\"") {
            return String(header[range.upperBound...].prefix { $0 != "\"" })
        }
        return nil
    }

    // MARK: Live

    /// Verbindet den WebSocket; bricht er ab, wird alle 3 s abgefragt.
    public func startLive() {
        guard socketTask == nil else { return }
        let task = URLSession.shared.webSocketTask(with: YtdlAPI.webSocketURL(api.environment))
        socketTask = task
        task.resume()
        isLive = true
        receive(on: task)
    }

    public func stopLive() {
        socketTask?.cancel(with: .goingAway, reason: nil)
        socketTask = nil
        pollTask?.cancel()
        pollTask = nil
        isLive = false
    }

    private func receive(on task: URLSessionWebSocketTask) {
        task.receive { [weak self] result in
            Task { @MainActor in
                guard let self, self.socketTask === task else { return }
                switch result {
                case .success(let message):
                    if case .string(let text) = message { self.apply(Data(text.utf8)) }
                    self.receive(on: task)
                case .failure:
                    self.socketTask = nil
                    self.isLive = false
                    self.startPolling()
                }
            }
        }
    }

    private func apply(_ data: Data) {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              json["type"] as? String == "job_update",
              let state = json["state"] as? [String: Any],
              let run = YtdlRun(json: state) else { return }
        if let index = runs.firstIndex(where: { $0.id == run.id }) {
            runs[index] = run
        } else {
            runs.insert(run, at: 0)
        }
        liveActivity.sync(runs)
    }

    private func startPolling() {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                guard let self else { return }
                await self.reload()
            }
        }
    }
}
