import ToolKit
import WebTools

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
            // v0.1: noch keine nativen Module. Geplant: Filesharing, ytdl (v0.2), Upscaler (v0.3) …
            ImmersiveWebToolFactory(toolIDs: ["windows-vm", "firefox"]),
        ],
        fallback: WebToolFactory()
    )
}
