// swift-tools-version: 6.2
import PackageDescription

// DevroeberKit: die gesamte App-Logik als lokales Swift Package.
// Das Xcode-Projekt enthält nur noch den @main-Einstieg und die Assets.
//
// Schichten (Abhängigkeiten nur von oben nach unten):
//   AppFeature   – App-Shell: Login, Tabs, Übersicht, Status, Einstellungen
//   WebTools     – generisches Web-Modul (WKWebView) für alle Tools ohne native Umsetzung
//   Tool…        – je natives Tool ein eigenes Target (ToolFilesharing, …)
//   AppleIntelligence – Sprachmodell auf dem Gerät (Foundation Models), z. B. Diktat zusammenfassen
//   ShareFeature – Teilen-Erweiterung (Inhalt lesen, an Tools senden)
//   AppleServices – Prüfungen für WeatherKit/CloudKit (Apple Karten braucht nichts)
//   ToolKit      – ToolModule-Protokoll, Factory, Registry, Tool-Katalog
//   DesignSystem – Designsystem „Schaltwerk“: Tokens, Schriften, Bausteine
//   Core         – API-Client, Login, Keychain, Modelle (ohne UI)
let package = Package(
    name: "DevroeberKit",
    platforms: [.iOS("27.0")],
    products: [
        .library(name: "AppFeature", targets: ["AppFeature"]),
        // Für die Widget-Erweiterung: nur API-Client und Modelle, ohne UI-Schichten.
        .library(name: "Core", targets: ["Core"]),
        // Widget: Bauteil-Nummern (ToolWiring) und Schriften „Schaltwerk“.
        .library(name: "ToolKit", targets: ["ToolKit"]),
        .library(name: "DesignSystem", targets: ["DesignSystem"]),
        // Teilen-Erweiterung: Ziele Filesharing, Upscaler, Diktat, ytdl.
        .library(name: "ShareFeature", targets: ["ShareFeature"]),
    ],
    targets: [
        .target(name: "Core"),
        .target(name: "DesignSystem", resources: [.copy("Resources/Fonts")]),
        .target(name: "ToolKit", dependencies: ["Core"]),
        .target(name: "AppleIntelligence"),
        .target(name: "ToolChrome", dependencies: ["Core", "ToolKit", "DesignSystem"]),
        .target(name: "ToolFilesharing", dependencies: ["Core", "ToolKit", "DesignSystem", "ToolChrome"]),
        .target(name: "ToolYtdl", dependencies: ["Core", "ToolKit", "DesignSystem", "ToolChrome"]),
        .target(name: "ToolUpscaler", dependencies: ["Core", "ToolKit", "DesignSystem", "ToolChrome"]),
        .target(name: "ToolDiktat", dependencies: ["Core", "ToolKit", "DesignSystem", "ToolChrome", "WebTools"]),
        .target(name: "ToolServerMonitor", dependencies: ["Core", "ToolKit", "DesignSystem", "ToolChrome"]),
        .target(name: "ToolDawarich", dependencies: ["Core", "ToolKit", "DesignSystem", "ToolChrome"]),
        .target(name: "WebTools", dependencies: ["Core", "ToolKit", "DesignSystem", "ToolChrome", "AppleIntelligence"]),
        .target(name: "AppleServices"),
        .target(name: "ShareFeature", dependencies: ["Core", "DesignSystem", "ToolFilesharing", "ToolYtdl", "ToolUpscaler", "ToolDiktat"]),
        .target(name: "AppFeature", dependencies: ["Core", "ToolKit", "DesignSystem", "ToolChrome", "WebTools", "AppleServices", "ToolFilesharing", "ToolYtdl", "ToolUpscaler", "ToolDiktat", "ToolServerMonitor", "ToolDawarich"]),
        .testTarget(name: "CoreTests", dependencies: ["Core"]),
        .testTarget(name: "ToolKitTests", dependencies: ["ToolKit"]),
        .testTarget(name: "DesignSystemTests", dependencies: ["DesignSystem"]),
        .testTarget(name: "ToolFilesharingTests", dependencies: ["ToolFilesharing"]),
        .testTarget(name: "ToolYtdlTests", dependencies: ["ToolYtdl"]),
        .testTarget(name: "ToolUpscalerTests", dependencies: ["ToolUpscaler"]),
        .testTarget(name: "ToolDiktatTests", dependencies: ["ToolDiktat"]),
        .testTarget(name: "ToolServerMonitorTests", dependencies: ["ToolServerMonitor"]),
        .testTarget(name: "ToolDawarichTests", dependencies: ["ToolDawarich"]),
        .testTarget(name: "ShareFeatureTests", dependencies: ["ShareFeature"]),
    ]
)
