import Foundation
import FoundationModels

/// Apple Intelligence auf dem Gerät (Framework Foundation Models).
/// Läuft offline, Texte verlassen das iPhone nicht. Braucht keine Capability im Developer-Portal.
/// Verfügbar nur auf Geräten mit Apple Intelligence (z. B. iPhone 15 Pro Max), nicht auf dem iPhone 12 Pro Max.
public enum OnDeviceAssistant {
    public enum Availability: Sendable, Equatable {
        case available
        case deviceNotEligible
        case appleIntelligenceOff
        case modelNotReady
        case other(String)

        public var isAvailable: Bool { self == .available }

        /// Klartext für die Oberfläche, wenn die Funktion fehlt.
        public var explanation: String {
            switch self {
            case .available: "Apple Intelligence ist bereit."
            case .deviceNotEligible: "Dieses Gerät unterstützt Apple Intelligence nicht."
            case .appleIntelligenceOff: "Apple Intelligence ist in den Einstellungen ausgeschaltet."
            case .modelNotReady: "Das Sprachmodell wird noch geladen. Bitte später erneut versuchen."
            case .other(let reason): "Apple Intelligence ist nicht verfügbar (\(reason))."
            }
        }
    }

    public static var availability: Availability {
        switch SystemLanguageModel.default.availability {
        case .available: .available
        case .unavailable(.deviceNotEligible): .deviceNotEligible
        case .unavailable(.appleIntelligenceNotEnabled): .appleIntelligenceOff
        case .unavailable(.modelNotReady): .modelNotReady
        case .unavailable(let reason): .other(String(describing: reason))
        }
    }

    /// Längere Texte werden gekürzt, damit sie ins Kontextfenster des kleinen Modells passen.
    static let maxInputCharacters = 12_000

    /// Fasst ein Diktat-Transkript zusammen: Titel, Zusammenfassung, Aufgaben.
    public static func digest(_ transcript: String) async throws -> TranscriptDigest {
        let text = String(transcript.prefix(maxInputCharacters))
        let session = LanguageModelSession(instructions: """
            Du bekommst das Transkript eines Diktats auf Deutsch. Antworte auf Deutsch. \
            Erfinde nichts, was nicht im Text steht. Wenn es keine Aufgaben gibt, gib eine leere Liste zurück.
            """)
        let response = try await session.respond(to: text, generating: TranscriptDigest.self)
        return response.content
    }
}

@Generable(description: "Auswertung eines Diktat-Transkripts")
public struct TranscriptDigest: Sendable, Equatable {
    @Guide(description: "Kurzer Titel, höchstens sechs Wörter")
    public var title: String

    @Guide(description: "Zusammenfassung in zwei bis vier Sätzen")
    public var summary: String

    @Guide(description: "Konkrete Aufgaben aus dem Text, je als kurzer Satz", .maximumCount(10))
    public var tasks: [String]
}
