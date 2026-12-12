import SwiftUI

public enum StatusLevel: Sendable, Hashable {
    case online, degraded, offline, unknown

    public var label: String {
        switch self {
        case .online: "Online"
        case .degraded: "Gestört"
        case .offline: "Offline"
        case .unknown: "Unbekannt"
        }
    }
}

/// Farbiger Punkt für den Live-Status eines Dienstes.
public struct StatusDot: View {
    @Environment(\.designTokens) private var tokens
    let level: StatusLevel

    public init(_ level: StatusLevel) {
        self.level = level
    }

    public var body: some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
            .accessibilityLabel(level.label)
    }

    private var color: Color {
        switch level {
        case .online: tokens.palette.online
        case .degraded: tokens.palette.degraded
        case .offline: tokens.palette.offline
        case .unknown: tokens.palette.unknown
        }
    }
}

/// Kleines Etikett, z. B. „Tailnet“.
public struct Badge: View {
    @Environment(\.designTokens) private var tokens
    let text: String
    let tint: Color

    public init(_ text: String, tint: Color) {
        self.text = text
        self.tint = tint
    }

    public var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, tokens.spacing.s - 2)
            .padding(.vertical, tokens.spacing.xxs)
            .foregroundStyle(tint)
            .background(tint.opacity(0.12), in: Capsule())
    }
}

/// Symbol-Kachel eines Tools. Inhalt, daher bewusst ohne Glas (HIG: Glas nur auf Steuerebene).
public struct ToolIcon: View {
    @Environment(\.designTokens) private var tokens
    let symbol: String
    var size: CGFloat

    public init(_ symbol: String, size: CGFloat = 36) {
        self.symbol = symbol
        self.size = size
    }

    public var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.48, weight: .medium))
            .foregroundStyle(tokens.palette.accent)
            .frame(width: size, height: size)
            .background(tokens.palette.iconBackground, in: RoundedRectangle(cornerRadius: tokens.radius.m, style: .continuous))
    }
}

/// Schwebende Steuerleiste aus Glas-Buttons (z. B. über Vollbild-Tools).
public struct FloatingGlassControls<Content: View>: View {
    @Environment(\.designTokens) private var tokens
    let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        GlassEffectContainer(spacing: tokens.spacing.s) {
            HStack(spacing: tokens.spacing.s) {
                content
            }
        }
    }
}
