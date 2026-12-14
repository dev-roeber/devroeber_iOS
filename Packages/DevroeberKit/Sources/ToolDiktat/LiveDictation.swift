#if canImport(AVFoundation) && os(iOS)
import AVFoundation
import Foundation
import Observation
import Core

/// Live-Diktat: Mikrofon → PCM16 mono 16 kHz → WebSocket `/diktat/ws/live`.
/// Der Dienst schickt Zwischentext (`partial`), sichert bei Ende den Text (`transcript_saved`)
/// und meldet nach dem Feinschliff `final` mit dem gespeicherten Diktat.
@MainActor
@Observable
public final class LiveDictation {
    public enum Phase: Equatable {
        case idle, connecting, recording, finishing, finished, failed(String)
    }

    public private(set) var phase: Phase = .idle
    public private(set) var committed = ""
    public private(set) var tentative = ""
    public private(set) var statusText: String?
    public private(set) var level: Float = 0
    public private(set) var elapsed: TimeInterval = 0
    /// ID des gespeicherten Diktats (nach `transcript_saved` bzw. `final`).
    public private(set) var dictationID: String?

    @ObservationIgnored private var streamer: PCMStreamer?
    @ObservationIgnored private var socket: URLSessionWebSocketTask?
    @ObservationIgnored private var startedAt: Date?
    @ObservationIgnored private var clock: Task<Void, Never>?
    @ObservationIgnored private let activity = DiktatLiveActivity()

    public init() {}

    public var isBusy: Bool { phase == .connecting || phase == .recording || phase == .finishing }
    public var text: String { [committed, tentative].filter { !$0.isEmpty }.joined(separator: " ") }

    public func start(api: APIClient, language: String, speakers: Bool) async {
        guard !isBusy else { return }
        committed = ""; tentative = ""; statusText = nil; dictationID = nil; elapsed = 0
        phase = .connecting
        guard await AVAudioApplication.requestRecordPermission() else {
            phase = .failed("Kein Mikrofonzugriff. In Einstellungen › devroeber › Mikrofon erlauben.")
            return
        }
        // Session auffrischen (stille Neuanmeldung) und Modell vorwärmen, wie die Weboberfläche.
        _ = try? await api.send(DiktatAPI.prepareLive)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement)
            try session.setActive(true)
        } catch {
            phase = .failed("Audio konnte nicht gestartet werden: \(error.localizedDescription)")
            return
        }
        let task = URLSession.shared.webSocketTask(with: DiktatAPI.liveURL(api.environment, language: language, speakers: speakers))
        socket = task
        task.resume()
        receive(on: task)
        do {
            let streamer = PCMStreamer(socket: task) { [weak self] value in
                Task { @MainActor in self?.level = value }
            }
            try streamer.start()
            self.streamer = streamer
        } catch {
            task.cancel(with: .goingAway, reason: nil)
            socket = nil
            phase = .failed("Mikrofon konnte nicht gestartet werden: \(error.localizedDescription)")
            return
        }
        phase = .recording
        let start = Date.now
        startedAt = start
        // Stopp aus der Live-Aktivität (Sperrbildschirm, Dynamic Island) ohne die App zu öffnen.
        DiktatControl.stopHandler = { [weak self] in self?.stop() }
        activity.start(language: language, startedAt: start)
        clock = Task { [weak self] in
            var tick = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard let self, let start = self.startedAt else { return }
                self.elapsed = Date.now.timeIntervalSince(start)
                tick += 1
                if tick % 4 == 0 { self.activity.update(level: self.level, text: self.text) }
            }
        }
    }

    /// Beendet die Aufnahme; der Dienst sichert den Text und macht den Feinschliff.
    public func stop() {
        guard phase == .recording else { return }
        stopAudio()
        phase = .finishing
        statusText = "Wird gesichert …"
        activity.finishing(duration: elapsed)
        socket?.send(.string(#"{"type":"stop"}"#)) { _ in }
    }

    /// Bricht ab und verwirft die Aufnahme.
    public func cancel() {
        stopAudio()
        activity.dismiss()
        socket?.send(.string(#"{"type":"cancel"}"#)) { _ in }
        socket?.cancel(with: .normalClosure, reason: nil)
        socket = nil
        phase = .idle
    }

    public func reset() {
        guard !isBusy else { return }
        phase = .idle
        committed = ""; tentative = ""; statusText = nil; dictationID = nil; elapsed = 0
    }

    private func stopAudio() {
        DiktatControl.stopHandler = nil
        streamer?.stop()
        streamer = nil
        clock?.cancel()
        clock = nil
        level = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func receive(on task: URLSessionWebSocketTask) {
        task.receive { [weak self] result in
            Task { @MainActor in
                guard let self, self.socket === task else { return }
                switch result {
                case .success(.string(let text)):
                    self.handle(Data(text.utf8))
                    self.receive(on: task)
                case .success:
                    self.receive(on: task)
                case .failure(let error):
                    self.socket = nil
                    self.stopAudio()
                    if self.phase == .finishing || self.dictationID != nil {
                        self.phase = .finished
                        self.activity.end(.finished, duration: self.elapsed, text: self.text)
                    } else if self.phase != .idle {
                        self.phase = .failed("Verbindung getrennt: \(error.localizedDescription)")
                        self.activity.end(.failed, duration: self.elapsed, text: self.text)
                    }
                }
            }
        }
    }

    private func handle(_ data: Data) {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let type = json["type"] as? String else { return }
        switch type {
        case "partial":
            committed = json["committed"] as? String ?? committed
            tentative = json["tentative"] as? String ?? ""
        case "status", "warning":
            statusText = json["message"] as? String
        case "error":
            statusText = json["message"] as? String
        case "transcript_saved":
            dictationID = (json["dictation"] as? [String: Any])?["id"] as? String ?? dictationID
            statusText = json["message"] as? String
        case "final":
            dictationID = (json["dictation"] as? [String: Any])?["id"] as? String ?? dictationID
            if let text = (json["dictation"] as? [String: Any])?["text_raw"] as? String {
                committed = text; tentative = ""
            }
            statusText = json["warning"] as? String
            phase = .finished
            activity.end(.finished, duration: elapsed, text: text)
            socket?.cancel(with: .normalClosure, reason: nil)
            socket = nil
        default:
            break
        }
    }
}

/// Läuft außerhalb des Main Actors: der Tap-Block wird auf dem Audio-Thread aufgerufen.
final class PCMStreamer: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let socket: URLSessionWebSocketTask
    private let onLevel: @Sendable (Float) -> Void
    private let target = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true)!

    init(socket: URLSessionWebSocketTask, onLevel: @escaping @Sendable (Float) -> Void) {
        self.socket = socket
        self.onLevel = onLevel
    }

    func start() throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard let converter = AVAudioConverter(from: format, to: target) else {
            throw NSError(domain: "devroeber.diktat", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Audioformat wird nicht unterstützt."])
        }
        let target = self.target
        let socket = self.socket
        let onLevel = self.onLevel
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
            onLevel(Self.rms(buffer))
            let ratio = target.sampleRate / format.sampleRate
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
            guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
            nonisolated(unsafe) var supplied = false
            var error: NSError?
            converter.convert(to: out, error: &error) { _, status in
                if supplied { status.pointee = .noDataNow; return nil }
                supplied = true
                status.pointee = .haveData
                return buffer
            }
            guard error == nil, out.frameLength > 0, let samples = out.int16ChannelData else { return }
            let data = Data(bytes: samples[0], count: Int(out.frameLength) * 2)
            socket.send(.data(data)) { _ in }
        }
        engine.prepare()
        try engine.start()
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }

    private static func rms(_ buffer: AVAudioPCMBuffer) -> Float {
        guard let channel = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for index in 0..<Int(buffer.frameLength) { sum += channel[index] * channel[index] }
        let rms = (sum / Float(buffer.frameLength)).squareRoot()
        return min(1, rms * 8)
    }
}
#endif
