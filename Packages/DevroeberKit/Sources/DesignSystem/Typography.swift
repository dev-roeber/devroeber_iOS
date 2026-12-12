import SwiftUI
import CoreText

/// Schriften des Designsystems: Inter Tight (Text) und JetBrains Mono (Zahlen, Ports, Zeiten).
/// Beide unter SIL Open Font License, als statische Schnitte im Paket gebündelt.
/// Alle Größen skalieren mit Dynamic Type; Mini-Beschriftungen sind mindestens 11 pt.
public enum SchaltwerkFonts {
    public static let interRegular = "InterTight-Regular"
    public static let interMedium = "InterTight-Medium"
    public static let interSemiBold = "InterTight-SemiBold"
    public static let monoRegular = "JetBrainsMonoRoman-Regular"
    public static let monoBold = "JetBrainsMonoRoman-Bold"

    public static var allPostScriptNames: [String] {
        [interRegular, interMedium, interSemiBold, monoRegular, monoBold]
    }

    nonisolated(unsafe) private static var registered = false

    /// Einmal beim App-Start aufrufen. Mehrfacher Aufruf ist harmlos.
    @MainActor
    public static func register() {
        guard !registered else { return }
        registered = true
        let urls = Bundle.module.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts")
            ?? Bundle.module.urls(forResourcesWithExtension: "ttf", subdirectory: nil)
            ?? []
        for url in urls {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

public struct Typography: Sendable {
    /// Inter Tight 600 · 40 – große Überschrift („Schaltwerk“).
    public var display: Font = .custom(SchaltwerkFonts.interSemiBold, size: 40, relativeTo: .largeTitle)
    /// Inter Tight 600 · 28 – Seitentitel.
    public var pageTitle: Font = .custom(SchaltwerkFonts.interSemiBold, size: 28, relativeTo: .title)
    /// Inter Tight 600 · 17 – Kartentitel.
    public var cardTitle: Font = .custom(SchaltwerkFonts.interSemiBold, size: 17, relativeTo: .headline)
    /// Inter Tight 600 · 13.5 → in der App 15 – Zeilentitel.
    public var rowTitle: Font = .custom(SchaltwerkFonts.interSemiBold, size: 15, relativeTo: .subheadline)
    /// Inter Tight 400 · 15 – Fließtext.
    public var body: Font = .custom(SchaltwerkFonts.interRegular, size: 15, relativeTo: .body)
    /// Inter Tight 400 · 13 – Erläuterungen.
    public var caption: Font = .custom(SchaltwerkFonts.interRegular, size: 13, relativeTo: .footnote)
    /// Inter Tight 600 · 11, versal, gesperrt – Kicker und Labels (Mockup 10.5 → mindestens 11).
    public var kicker: Font = .custom(SchaltwerkFonts.interSemiBold, size: 11, relativeTo: .caption2)
    /// JetBrains Mono 700 · 15 – Messwerte.
    public var metric: Font = .custom(SchaltwerkFonts.monoBold, size: 15, relativeTo: .subheadline)
    /// JetBrains Mono 700 · 28 – große Messwerte.
    public var metricLarge: Font = .custom(SchaltwerkFonts.monoBold, size: 28, relativeTo: .title)
    /// JetBrains Mono 400 · 11 – Ports, Bauteile, Zeiten.
    public var meta: Font = .custom(SchaltwerkFonts.monoRegular, size: 11, relativeTo: .caption2)

    // Kompatible Namen
    public var rowSubtitle: Font { meta }

    public init() {}
}
