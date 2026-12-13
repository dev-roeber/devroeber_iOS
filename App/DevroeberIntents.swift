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

/// Tools, die Siri öffnen kann (IDs wie `ToolCatalog`).
enum ToolChoice: String, AppEnum {
    case filesharing, ytdl, upscaler, diktat, dawarich
    case serverMonitor = "server-monitor"
    case windowsVM = "windows-vm"
    case firefox
    case kiChat = "ki-chat"
    case n8n, shadowbroker, phonebox
    case browserRunner = "browser-runner"

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Tool" }
    static var caseDisplayRepresentations: [ToolChoice: DisplayRepresentation] { [
        .filesharing: "Filesharing", .ytdl: "ytdl", .upscaler: "Upscaler", .diktat: "Diktat",
        .dawarich: "Dawarich", .serverMonitor: "Server Monitor", .windowsVM: "Windows-VM",
        .firefox: "Firefox", .kiChat: "KI-Chat", .n8n: "n8n", .shadowbroker: "Shadowbroker",
        .phonebox: "PhoneBox", .browserRunner: "Browser Runner",
    ] }
}

/// „Öffne Diktat in devroeber“: startet die App direkt auf der Tool-Seite.
struct OpenToolIntent: AppIntent {
    static let title: LocalizedStringResource = "Tool öffnen"
    static let description = IntentDescription("Öffnet ein Tool von devroeber direkt in der App.")
    static let openAppWhenRun = true

    @Parameter(title: "Tool")
    var tool: ToolChoice

    @MainActor
    func perform() async throws -> some IntentResult {
        AppModel.shared.requestedToolID = tool.rawValue
        return .result()
    }
}

/// „Laufende Jobs in devroeber“: zählt aktive Aufträge in ytdl, Diktat und Upscaler.
struct RunningJobsIntent: AppIntent {
    static let title: LocalizedStringResource = "Laufende Jobs"
    static let description = IntentDescription("Sagt, wie viele Aufträge in ytdl, Diktat und Upscaler laufen.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let sentence = await AppModel.shared.jobsSentence()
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
        AppShortcut(intent: OpenToolIntent(),
                    phrases: ["Öffne \(\.$tool) in \(.applicationName)", "\(\.$tool) in \(.applicationName) öffnen"],
                    shortTitle: "Tool öffnen",
                    systemImageName: "square.grid.2x2")
        AppShortcut(intent: RunningJobsIntent(),
                    phrases: ["Laufende Jobs in \(.applicationName)", "Was läuft in \(.applicationName)"],
                    shortTitle: "Laufende Jobs",
                    systemImageName: "list.bullet.rectangle")
    }
}
