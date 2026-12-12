import Foundation

/// Bremst Login-Versuche der App unter das Server-Limit (5/min, Lockout 15 min nach 5 Fehlversuchen).
/// Die App erlaubt höchstens `maxAttempts` Versuche pro `window`; nach einer 429-Antwort pausiert sie komplett.
public actor LoginThrottle {
    private var attempts: [Date] = []
    private var blockedUntil: Date?
    private let maxAttempts: Int
    private let window: TimeInterval
    private let lockout: TimeInterval
    private let now: @Sendable () -> Date

    public init(maxAttempts: Int = 3, window: TimeInterval = 60, lockout: TimeInterval = 15 * 60,
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.maxAttempts = maxAttempts
        self.window = window
        self.lockout = lockout
        self.now = now
    }

    /// Reserviert einen Versuch oder wirft `.loginThrottled`.
    public func acquire() throws {
        let current = now()
        if let blockedUntil, current < blockedUntil {
            throw APIError.loginThrottled(retryAfter: blockedUntil.timeIntervalSince(current))
        }
        attempts.removeAll { current.timeIntervalSince($0) >= window }
        if attempts.count >= maxAttempts, let oldest = attempts.first {
            throw APIError.loginThrottled(retryAfter: window - current.timeIntervalSince(oldest))
        }
        attempts.append(current)
    }

    /// Nach einer 429-Antwort: komplette Pause für die Lockout-Dauer.
    public func registerServerLockout() {
        blockedUntil = now().addingTimeInterval(lockout)
    }
}
