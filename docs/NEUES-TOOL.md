# Ein Tool nativ umsetzen

Beispiel Filesharing (umgesetzt 2026-12-12, siehe `Sources/ToolFilesharing/`). Zusätzlich: Testtarget im Paket und im Schema `Devroeber` eintragen, Target in `scripts/linux-test.sh` ausschließen, Endpunkt-Felder aus dem Dienst-Code im Toolbox-Repo übernehmen, nicht raten.

1. **Target anlegen** in `Packages/DevroeberKit/Package.swift`:
   ```swift
   .target(name: "ToolFilesharing", dependencies: ["Core", "ToolKit", "DesignSystem", "ToolChrome"]),
   ```
   und `"ToolFilesharing"` zu den Abhängigkeiten von `AppFeature` hinzufügen.

2. **Modul + Factory** in `Sources/ToolFilesharing/`:
   ```swift
   import SwiftUI
   import Core
   import ToolKit

   public struct FilesharingToolFactory: ToolModuleFactory {
       public let name = "filesharing"
       public init() {}
       public func canHandle(_ d: ToolDescriptor) -> Bool { d.id == "filesharing" }
       public func makeModule(for d: ToolDescriptor) -> any ToolModule { FilesharingModule(descriptor: d) }
   }

   struct FilesharingModule: ToolModule {
       let descriptor: ToolDescriptor
       @MainActor func makeRootView(context: ToolContext) -> AnyView {
           AnyView(FilesharingView(descriptor: descriptor, context: context))
       }
   }
   ```

3. **Seite** in den gemeinsamen Rahmen setzen (Design Abschnitt 5), Inhalt und Aktionsleiste kommen vom Tool:
   ```swift
   ToolPage(descriptor: descriptor, context: context, taglines: ["Senden 10 GiB/Datei"]) {
       // Inhaltskarten (SurfaceCard)
   } actions: {
       Button("Datei senden") { … }.buttonStyle(.glassProminent)   // genau eine Hauptaktion
   }
   ```
   Route und Signalweg stehen in `ToolKit/ToolWiring.swift`.

4. **Endpoints** als `Endpoint<Antworttyp>` definieren und mit `context.api.send(...)` aufrufen –
   Sitzung und stille Neuanmeldung sind damit automatisch abgedeckt.

5. **Registrieren** in `AppFeature/ToolModules.swift`: `FilesharingToolFactory()` vor den anderen
   Factories eintragen. Fertig – das Web-Modul wird für dieses Tool nicht mehr verwendet.

6. **Katalog** (`ToolKit/ToolCatalog.swift`): Symbol/Reihenfolge anpassen, falls nötig.
   Die `id` (`filesharing`) kommt von dort.
