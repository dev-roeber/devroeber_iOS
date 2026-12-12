import SwiftUI

/// Austauschbare Design-Tokens. Die finale Richtung (Canvas A–F) wählt Sebastian noch;
/// bis dahin gilt `.neutral` = Systemfarben + Liquid Glass. Eine neue Richtung ist nur
/// ein weiterer statischer Wert hier und eine Zeile in `AppFeature/RootView`.
public struct DesignTokens: Sendable {
    public struct Spacing: Sendable {
        public var xxs: CGFloat = 2
        public var xs: CGFloat = 4
        public var s: CGFloat = 8
        public var m: CGFloat = 12
        public var l: CGFloat = 16
        public var xl: CGFloat = 24
        public var xxl: CGFloat = 32
    }

    public struct Radius: Sendable {
        public var s: CGFloat = 6
        public var m: CGFloat = 10
        public var l: CGFloat = 16
        public var xl: CGFloat = 24
    }

    public struct Palette: Sendable {
        public var accent: Color
        public var online: Color
        public var degraded: Color
        public var offline: Color
        public var unknown: Color
        public var tailnet: Color
        public var iconBackground: Color
    }

    public struct Typography: Sendable {
        /// Zahlen und Adressen: Monospace für ruhige, dichte Spalten.
        public var metric: Font = .system(.caption, design: .monospaced)
        public var rowTitle: Font = .body.weight(.semibold)
        public var rowSubtitle: Font = .caption
    }

    public var spacing = Spacing()
    public var radius = Radius()
    public var palette: Palette
    public var typography = Typography()

    public init(palette: Palette) {
        self.palette = palette
    }

    public static let neutral = DesignTokens(palette: Palette(
        accent: .accentColor,
        online: .green,
        degraded: .orange,
        offline: .red,
        unknown: .secondary,
        tailnet: .indigo,
        iconBackground: Color.accentColor.opacity(0.14)
    ))
}

public extension EnvironmentValues {
    @Entry var designTokens: DesignTokens = .neutral
}
