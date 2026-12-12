import SwiftUI

/// Kicker: Inter Tight 600, versal, gesperrt, gold.
public struct Kicker: View {
    @Environment(\.designTokens) private var tokens
    let text: String
    var color: Color?

    public init(_ text: String, color: Color? = nil) {
        self.text = text
        self.color = color
    }

    public var body: some View {
        Text(text.uppercased())
            .font(tokens.typography.kicker)
            .tracking(1)
            .foregroundStyle(color ?? tokens.palette.gold)
            .lineLimit(1)
    }
}

/// Kopf einer Seite: Kicker, Titel, Unterzeile.
public struct PageHeader: View {
    @Environment(\.designTokens) private var tokens
    let kicker: String
    let title: String
    let subtitle: String?

    public init(kicker: String, title: String, subtitle: String? = nil) {
        self.kicker = kicker
        self.title = title
        self.subtitle = subtitle
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: tokens.spacing.xs) {
            Kicker(kicker)
            Text(title)
                .font(tokens.typography.pageTitle)
                .tracking(-0.8)
                .foregroundStyle(tokens.palette.text)
            if let subtitle {
                Text(subtitle)
                    .font(tokens.typography.meta)
                    .foregroundStyle(tokens.palette.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Inhaltskarte: feste Fläche #0B1220 (kein Glas), Radius 22, feine Kante.
public struct SurfaceCard<Content: View>: View {
    @Environment(\.designTokens) private var tokens
    let content: Content
    var padding: CGFloat?

    public init(padding: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        content
            .padding(padding ?? tokens.spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tokens.palette.surface, in: RoundedRectangle(cornerRadius: tokens.radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: tokens.radius.card, style: .continuous)
                    .strokeBorder(tokens.palette.surfaceLine.opacity(0.7), lineWidth: 0.5)
            )
    }
}

/// Bauteil-Kennung wie „U3“ oder „J2“: Mono, gold, im Chip.
public struct PartTag: View {
    @Environment(\.designTokens) private var tokens
    let part: String

    public init(_ part: String) {
        self.part = part
    }

    public var body: some View {
        Text(part)
            .font(tokens.typography.meta.weight(.bold))
            .foregroundStyle(tokens.palette.gold)
            .frame(minWidth: 30)
            .padding(.vertical, 3)
            .background(tokens.palette.gold.opacity(0.1), in: RoundedRectangle(cornerRadius: tokens.radius.chip, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: tokens.radius.chip, style: .continuous)
                    .strokeBorder(tokens.palette.gold.opacity(0.45), lineWidth: 0.5)
            )
            .accessibilityLabel("Bauteil \(part)")
    }
}

/// Zone eines Signalwegs.
public enum Zone: String, Sendable, Hashable, CaseIterable {
    case device, `public`, tailnet, `internal`

    public var label: String {
        switch self {
        case .device: "GERÄT"
        case .public: "PUBLIC"
        case .tailnet: "TAILNET"
        case .internal: "INTERN"
        }
    }

    /// Kurzform für Listen (PUB, TAI, INT).
    public var shortLabel: String {
        switch self {
        case .device: "DEV"
        case .public: "PUB"
        case .tailnet: "TAI"
        case .internal: "INT"
        }
    }

    public func color(_ palette: DesignTokens.Palette) -> Color {
        switch self {
        case .device: palette.textSecondary
        case .public: palette.signalRed
        case .tailnet: palette.cyan
        case .internal: palette.mint
        }
    }
}

/// Kleines Zonen-Etikett (PUB/TAI/INT).
public struct ZoneTag: View {
    @Environment(\.designTokens) private var tokens
    let zone: Zone

    public init(_ zone: Zone) {
        self.zone = zone
    }

    public var body: some View {
        Text(zone.shortLabel)
            .font(tokens.typography.meta.weight(.bold))
            .foregroundStyle(zone.color(tokens.palette))
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(zone.color(tokens.palette).opacity(0.6), lineWidth: 0.5)
            )
            .accessibilityLabel("Zone \(zone.label)")
    }
}

/// Allgemeines Etikett (z. B. „nur Admin“).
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
            .font(tokens.typography.meta.weight(.bold))
            .padding(.horizontal, tokens.spacing.s - 2)
            .padding(.vertical, tokens.spacing.xxs)
            .foregroundStyle(tint)
            .background(tint.opacity(0.12), in: Capsule())
    }
}

/// Symbol-Kachel eines Tools (Inhalt, kein Glas).
public struct ToolIcon: View {
    @Environment(\.designTokens) private var tokens
    let symbol: String
    var size: CGFloat
    var tint: Color?

    public init(_ symbol: String, size: CGFloat = 36, tint: Color? = nil) {
        self.symbol = symbol
        self.size = size
        self.tint = tint
    }

    public var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .medium))
            .foregroundStyle(tint ?? tokens.palette.cyan)
            .frame(width: size, height: size)
            .background(tokens.palette.groundDeep, in: RoundedRectangle(cornerRadius: tokens.radius.chip + 3, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: tokens.radius.chip + 3, style: .continuous)
                    .strokeBorder(tokens.palette.gold.opacity(0.35), lineWidth: 0.5)
            )
    }
}

/// Messwert in JetBrains Mono mit Beschriftung.
public struct Metric: View {
    @Environment(\.designTokens) private var tokens
    let value: String
    let label: String
    var color: Color?
    var large: Bool

    public init(_ value: String, label: String, color: Color? = nil, large: Bool = false) {
        self.value = value
        self.label = label
        self.color = color
        self.large = large
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(large ? tokens.typography.metricLarge : tokens.typography.metric)
                .foregroundStyle(color ?? tokens.palette.text)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Kicker(label, color: tokens.palette.textMuted)
        }
        .accessibilityElement(children: .combine)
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

/// Seitenhintergrund: Grund #05070C mit feinem Leiterbahn-Raster.
public struct SchaltwerkBackground: View {
    @Environment(\.designTokens) private var tokens

    public init() {}

    public var body: some View {
        ZStack {
            tokens.palette.ground
            Canvas { context, size in
                let step: CGFloat = 24
                var path = Path()
                var x: CGFloat = 0
                while x <= size.width {
                    var y: CGFloat = 0
                    while y <= size.height {
                        path.addEllipse(in: CGRect(x: x - 0.6, y: y - 0.6, width: 1.2, height: 1.2))
                        y += step
                    }
                    x += step
                }
                context.fill(path, with: .color(tokens.palette.gold.opacity(0.08)))
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
