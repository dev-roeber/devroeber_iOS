import AppIntents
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

/// Link an ytdl übergeben: startet direkt einen Auftrag (`POST /ytdl/api/jobs`), auch aus dem Teilen-Menü.
struct OpenLinkInYtdlIntent: AppIntent {
    static let title: LocalizedStringResource = "Link mit ytdl laden"
    static let description = IntentDescription("Startet in ytdl auf devroeber einen Download für den Link.")

    @Parameter(title: "Link")
    var link: URL

    @Parameter(title: "Nur Audio (MP3)", default: false)
    var audioOnly: Bool

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let sentence = await AppModel.shared.startYtdl(url: link, audioOnly: audioOnly)
        return .result(dialog: IntentDialog(stringLiteral: sentence))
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
