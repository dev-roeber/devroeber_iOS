import ToolKit
import WebTools
import ToolFilesharing
import ToolYtdl
import ToolUpscaler
import ToolDiktat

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
            // Geplant: Dawarich, Server Monitor … (Reihenfolge laut Sebastian)
            ImmersiveWebToolFactory(toolIDs: ["windows-vm", "firefox"]),
        ],
        fallback: WebToolFactory()
    )
}
