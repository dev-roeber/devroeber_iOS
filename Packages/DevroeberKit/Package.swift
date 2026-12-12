// swift-tools-version: 6.2
import PackageDescription

// DevroeberKit: die gesamte App-Logik als lokales Swift Package.
// Das Xcode-Projekt enthält nur noch den @main-Einstieg und die Assets.
//
// Schichten (Abhängigkeiten nur von oben nach unten):
//   AppFeature   – App-Shell: Login, Tabs, Übersicht, Status, Einstellungen
//   WebTools     – generisches Web-Modul (WKWebView) für alle Tools ohne native Umsetzung
//   <Tool…>      – künftig je Tool ein eigenes Target (z. B. ToolFilesharing)
//   AppleIntelligence – Sprachmodell auf dem Gerät (Foundation Models), z. B. Diktat zusammenfassen
//   AppleServices – Prüfungen für WeatherKit/CloudKit (Apple Karten braucht nichts)
//   ToolKit      – ToolModule-Protokoll, Factory, Registry, Tool-Katalog
//   DesignSystem – Designsystem „Schaltwerk“: Tokens, Schriften, Bausteine
//   Core         – API-Client, Login, Keychain, Modelle (ohne UI)
let package = Package(
    name: "DevroeberKit",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "AppFeature", targets: ["AppFeature"]),
    ],
    targets: [
        .target(name: "Core"),
        .target(name: "DesignSystem", resources: [.copy("Resources/Fonts")]),
        .target(name: "ToolKit", dependencies: ["Core"]),
        .target(name: "AppleIntelligence"),
        .target(name: "WebTools", dependencies: ["Core", "ToolKit", "DesignSystem", "AppleIntelligence"]),
        .target(name: "AppleServices"),
        .target(name: "AppFeature", dependencies: ["Core", "ToolKit", "DesignSystem", "WebTools", "AppleServices"]),
        .testTarget(name: "CoreTests", dependencies: ["Core"]),
        .testTarget(name: "ToolKitTests", dependencies: ["ToolKit"]),
        .testTarget(name: "DesignSystemTests", dependencies: ["DesignSystem"]),
    ]
)
