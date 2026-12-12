import SwiftUI

public enum StatusLevel: Sendable, Hashable {
    case online, degraded, offline, unknown

    public var label: String {
        switch self {
        case .online: "läuft"
        case .degraded: "wartet"
        case .offline: "gestört"
        case .unknown: "keine Daten"
        }
    }

    /// Nicht-OK-Zustände blinken (Board 0).
    public var blinks: Bool { self == .degraded || self == .offline }

    public func color(_ palette: DesignTokens.Palette) -> Color {
        switch self {
        case .online: palette.mint
        case .degraded: palette.amber
        case .offline: palette.coral
        case .unknown: palette.textMuted
        }
    }
}

/// Blinkender Zustand, respektiert „Bewegung reduzieren“.
struct BlinkModifier: ViewModifier {
    let active: Bool
    let period: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if active && !reduceMotion {
            TimelineView(.periodic(from: .now, by: period / 2)) { context in
                let phase = Int(context.date.timeIntervalSinceReferenceDate / (period / 2)) % 2
                content.opacity(phase == 0 ? 1 : 0.25)
            }
        } else {
            content
        }
    }
}

extension View {
    func blinking(_ active: Bool, period: Double) -> some View {
        modifier(BlinkModifier(active: active, period: period))
    }
}

/// Farbiger Punkt für einen Zustand.
public struct StatusDot: View {
    @Environment(\.designTokens) private var tokens
    let level: StatusLevel

    public init(_ level: StatusLevel) {
        self.level = level
    }

    public var body: some View {
        Circle()
            .fill(level.color(tokens.palette))
            .frame(width: 7, height: 7)
            .shadow(color: level.color(tokens.palette).opacity(0.7), radius: 3)
            .blinking(level.blinks, period: tokens.motion.ledPeriod * 2)
            .accessibilityLabel(level.label)
    }
}

/// Status-Pille: Kapsel mit LED-Punkt und Klartext (z. B. „läuft“, „403 nur Admin“).
/// Steuer-Element, daher Glas.
public struct StatusPill: View {
    @Environment(\.designTokens) private var tokens
    let level: StatusLevel
    let text: String?

    public init(_ level: StatusLevel, text: String? = nil) {
        self.level = level
        self.text = text
    }

    public var body: some View {
        HStack(spacing: 6) {
            StatusDot(level)
            Text(text ?? level.label)
                .font(tokens.typography.meta)
                .foregroundStyle(level == .unknown ? tokens.palette.textMuted : level.color(tokens.palette))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .glassEffect(.regular, in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

/// LED-Trio rechts in jeder Einschub-Zeile: aktiv · wartet · Fehler.
/// Blinkt nur bei echter Aktivität (Takt 0,5–0,9 s).
public struct LEDTrio: View {
    @Environment(\.designTokens) private var tokens
    let level: StatusLevel
    let active: Bool

    public init(_ level: StatusLevel, active: Bool = false) {
        self.level = level
        self.active = active
    }

    public var body: some View {
        HStack(spacing: 3) {
            led(tokens.palette.mint, on: level == .online, blink: active)
            led(tokens.palette.amber, on: level == .degraded, blink: true)
            led(tokens.palette.coral, on: level == .offline, blink: true)
        }
        .accessibilityElement()
        .accessibilityLabel(level.label)
    }

    private func led(_ color: Color, on: Bool, blink: Bool) -> some View {
        Circle()
            .fill(on ? color : tokens.palette.surfaceLine)
            .frame(width: tokens.size.led, height: tokens.size.led)
            .shadow(color: on ? color.opacity(0.8) : .clear, radius: 2.5)
            .blinking(on && blink, period: tokens.motion.ledPeriod)
    }
}
