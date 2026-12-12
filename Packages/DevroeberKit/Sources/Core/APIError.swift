import Foundation

public enum APIError: Error, Sendable, Equatable, LocalizedError {
    /// Keine gültige Sitzung und keine gespeicherten Zugangsdaten für eine stille Neuanmeldung.
    case notLoggedIn
    case invalidCredentials
    /// Server-Rate-Limit (5/min) oder Lockout (15 min) getroffen.
    case rateLimited(String?)
    /// Die App hält sich selbst zurück, um das Server-Limit nicht zu reißen.
    case loginThrottled(retryAfter: TimeInterval)
    case forbidden(String?)
    case server(status: Int, message: String?)
    case transport(String)
    case decoding(String)

    public var errorDescription: String? {
        switch self {
        case .notLoggedIn:
            return "Nicht angemeldet."
        case .invalidCredentials:
            return "Benutzername oder Passwort falsch."
        case .rateLimited(let message):
            return message ?? "Zu viele Anmeldeversuche. Bitte in 15 Minuten erneut versuchen."
        case .loginThrottled(let seconds):
            return "Zu viele Anmeldeversuche. Bitte in \(Int(seconds.rounded(.up))) s erneut versuchen."
        case .forbidden(let message):
            return message ?? "Keine Berechtigung."
        case .server(let status, let message):
            return message.map { "Serverfehler \(status): \($0)" } ?? "Serverfehler \(status)."
        case .transport(let message):
            return "Keine Verbindung zum Server (\(message))."
        case .decoding(let message):
            return "Unerwartete Serverantwort (\(message))."
        }
    }
}
