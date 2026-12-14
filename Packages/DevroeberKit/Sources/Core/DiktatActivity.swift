import Foundation

/// Steuerung einer laufenden Live-Aufnahme von außerhalb der Diktat-Seite (Live-Aktivität,
/// Dynamic Island). Die Aufnahme meldet sich hier an; der Stopp-Knopf ruft `stop()` im App-Prozess.
@MainActor
public enum DiktatControl {
    public static var stopHandler: (@MainActor () -> Void)?

    /// true, wenn eine Aufnahme lief und gestoppt wurde.
    @discardableResult
    public static func stop() -> Bool {
        guard let handler = stopHandler else { return false }
        handler()
        return true
    }
}

#if canImport(ActivityKit) && os(iOS)
import ActivityKit
import AppIntents

/// Live-Aktivität für ein laufendes Live-Diktat: Pegel, Dauer, Phase (Ausbauidee 25).
public struct DiktatActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public enum Phase: String, Codable, Sendable { case recording, finishing, finished, failed }

        public var phase: Phase
        /// Aufnahmebeginn; die Dauer zählt das System selbst hoch (`Text(timerInterval:)`).
        public var startedAt: Date
        /// Dauer bei Ende (dann zählt nichts mehr).
        public var duration: TimeInterval?
        /// Pegel 0…1, gerundet auf Zehntel, damit nicht jede Schwankung eine Aktualisierung auslöst.
        public var level: Double
        /// Letzte Wörter des Zwischentexts.
        public var snippet: String?

        public init(phase: Phase, startedAt: Date, duration: TimeInterval? = nil, level: Double, snippet: String?) {
            self.phase = phase
            self.startedAt = startedAt
            self.duration = duration
            self.level = level
            self.snippet = snippet
        }
    }

    public var language: String

    public init(language: String) {
        self.language = language
    }
}

/// Stopp-Knopf in der Live-Aktivität. Läuft im App-Prozess (LiveActivityIntent), ohne die App zu öffnen.
public struct StopDiktatIntent: LiveActivityIntent {
    public static var title: LocalizedStringResource { "Diktat stoppen" }
    public static var description: IntentDescription { IntentDescription("Beendet die laufende Live-Aufnahme; der Text wird gesichert.") }

    public init() {}

    public func perform() async throws -> some IntentResult {
        await MainActor.run { _ = DiktatControl.stop() }
        return .result()
    }
}
#endif

/// Hilfen für den Inhalt der Live-Aktivität (auch unter Linux testbar).
public enum DiktatActivityText {
    /// Pegel auf Zehntel runden.
    public static func quantized(_ level: Float) -> Double {
        (Double(min(max(level, 0), 1)) * 10).rounded() / 10
    }

    /// Die letzten Wörter eines Textes, höchstens `maxLength` Zeichen, vorne mit „…“.
    public static func snippet(_ text: String, maxLength: Int = 60) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard trimmed.count > maxLength else { return trimmed }
        let tail = trimmed.suffix(maxLength)
        if let space = tail.firstIndex(of: " ") {
            return "…" + tail[tail.index(after: space)...]
        }
        return "…" + tail
    }

    /// Dauer als m:ss.
    public static func duration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
