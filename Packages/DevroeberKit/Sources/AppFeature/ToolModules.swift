import ToolKit
import WebTools
import ToolFilesharing
import ToolYtdl
import ToolUpscaler
import ToolDiktat
import ToolServerMonitor
import ToolDawarich

/// Zentrale Liste der Tool-Module. Hier wird ein neues natives Tool eingehängt:
///
///     ToolModules.registry = ToolRegistry(factories: [
///         FilesharingToolFactory(),          // ← neues Target „ToolFilesharing“
///         ImmersiveWebToolFactory(...),
///     ], fallback: WebToolFactory())
///
/// Alles, was keine Factory übernimmt, öffnet automatisch als Web-Modul.
public enum ToolModules {
    public static let registry = ToolRegistry(
        factories: [
            FilesharingToolFactory(),
            YtdlToolFactory(),
            UpscalerToolFactory(),
            DiktatToolFactory(),
            MonitorToolFactory(),
            DawarichToolFactory(),
            ImmersiveWebToolFactory(toolIDs: ["windows-vm", "firefox"]),
            StatusToolFactory(toolIDs: ["ki-chat", "n8n", "shadowbroker", "browser-runner", "phonebox"]),
        ],
        fallback: WebToolFactory()
    )
}
