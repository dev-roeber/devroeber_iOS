import AppIntents
import UIKit
import AppFeature

/// „Hey Siri, Serverstatus in devroeber“: liest /api/tools/health und antwortet in Klartext.
struct ServerStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Serverstatus"
    static let description = IntentDescription("Sagt, wie viele Dienste auf devroeber laufen und welche gestört sind.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let sentence = await AppModel.shared.statusSentence()
        return .result(dialog: IntentDialog(stringLiteral: sentence))
    }
}

/// Link an ytdl übergeben: kopiert den Link und öffnet ytdl in der App zum Einfügen.
/// (Ein direkter Download-Auftrag folgt, sobald die ytdl-API in der App angebunden ist.)
struct OpenLinkInYtdlIntent: AppIntent {
    static let title: LocalizedStringResource = "Link mit ytdl laden"
    static let description = IntentDescription("Kopiert den Link und öffnet ytdl in devroeber.")
    static let openAppWhenRun = true

    @Parameter(title: "Link")
    var link: URL

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        UIPasteboard.general.url = link
        AppModel.shared.requestedToolID = "ytdl"
        return .result(dialog: "Link kopiert. In ytdl einfügen und starten.")
    }
}

struct DevroeberShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ServerStatusIntent(),
                    phrases: ["Serverstatus in \(.applicationName)", "Wie läuft \(.applicationName)"],
                    shortTitle: "Serverstatus",
                    systemImageName: "server.rack")
        AppShortcut(intent: OpenLinkInYtdlIntent(),
                    phrases: ["Link mit ytdl in \(.applicationName) laden"],
                    shortTitle: "Link mit ytdl",
                    systemImageName: "arrow.down.circle")
    }
}
