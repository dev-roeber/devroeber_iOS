import SwiftUI

/// Designsystem „Schaltwerk“ (freigegeben 2026-12-12, Canvas-Version 1797115758-14f1).
/// Quelle der Werte: /mnt/project-files/design/schaltwerk-tokens.json bzw. Canvas Board 0.
///
/// Regeln: Glas nur auf der Steuerebene (Tab-Leiste, Toolbars, Sheets, Buttons, Segmente),
/// Inhaltskarten sind feste Flächen. Gold = Struktur, Farbe = Zustand, Cyan = Daten/Auswahl.
public struct DesignTokens: Sendable {
    public struct Palette: Sendable {
        public var ground = Color(hex: 0x05070C)
        public var groundDeep = Color(hex: 0x030409)
        public var surface = Color(hex: 0x0B1220)
        public var surfaceLine = Color(hex: 0x2A3345)
        public var gold = Color(hex: 0xE2B55A)
        public var cyan = Color(hex: 0x67E8F9)
        public var cyanLight = Color(hex: 0xC9FBFD)
        public var mint = Color(hex: 0x5EEAD4)
        public var signalRed = Color(hex: 0xFF4D5E)
        public var amber = Color(hex: 0xFBBF24)
        public var coral = Color(hex: 0xFB7185)
        public var text = Color(hex: 0xEEF2F7)
        public var textSecondary = Color(hex: 0xC4CBD8)
        public var textMuted = Color(hex: 0x8A94A7)
        public var onPrimary = Color(hex: 0x06121C)
        /// Heatmap-Skala 0 (ruhig) … 5 (Spitze).
        public var heatmap: [Color] = [0x0D1519, 0x0F6B6A, 0x19A59A, 0x5EEAD4, 0x9FD5A4, 0xE2B55A].map { Color(hex: $0) }

        // Kompatible Namen für bestehende Bausteine.
        public var accent: Color { cyan }
        public var online: Color { mint }
        public var degraded: Color { amber }
        public var offline: Color { coral }
        public var unknown: Color { textMuted }
        public var tailnet: Color { cyan }
    }

    public struct Spacing: Sendable {
        public var xxs: CGFloat = 2
        public var xs: CGFloat = 4
        public var s: CGFloat = 8
        public var card: CGFloat = 10
        public var m: CGFloat = 12
        public var l: CGFloat = 16
        public var xl: CGFloat = 24
        public var xxl: CGFloat = 32
        /// Seitenrand Hochformat.
        public var page: CGFloat = 16
        /// Seitenrand Querformat (Dynamic Island, Rundung).
        public var pageLandscape: CGFloat = 58
    }

    public struct Radius: Sendable {
        public var chip: CGFloat = 7
        public var tile: CGFloat = 16
        public var card: CGFloat = 22
        public var button: CGFloat = 28
        public var sheet: CGFloat = 44
        // Kompatibel
        public var s: CGFloat { chip }
        public var m: CGFloat { 10 }
        public var l: CGFloat { tile }
        public var xl: CGFloat { card }
    }

    public struct Size: Sendable {
        public var primaryButtonHeight: CGFloat = 56
        public var iconButton: CGFloat = 44
        public var listRow: CGFloat = 38
        public var led: CGFloat = 5
    }

    public struct Motion: Sendable {
        /// Lichtpunkt auf aktiven Leiterbahnen.
        public var signalDuration: Double = 1.6
        /// LED-Takt bei Aktivität.
        public var ledPeriod: Double = 0.7
        /// Fortschrittsring.
        public var ring: Animation = .spring(response: 1.8, dampingFraction: 0.85)
    }

    public var palette = Palette()
    public var spacing = Spacing()
    public var radius = Radius()
    public var size = Size()
    public var motion = Motion()
    public var typography = Typography()

    public init() {}

    public static let schaltwerk = DesignTokens()
    /// Früherer Name, zeigt jetzt ebenfalls auf Schaltwerk.
    public static let neutral = DesignTokens.schaltwerk
}

public extension EnvironmentValues {
    @Entry var designTokens: DesignTokens = .schaltwerk
}

public extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}
