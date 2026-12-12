# Ein Tool nativ umsetzen

Beispiel Filesharing (umgesetzt 2026-12-12, siehe `Sources/ToolFilesharing/`). Zusätzlich: Testtarget im Paket und im Schema `Devroeber` eintragen, Target in `scripts/linux-test.sh` ausschließen, Endpunkt-Felder aus dem Dienst-Code im Toolbox-Repo übernehmen, nicht raten.

1. **Target anlegen** in `Packages/DevroeberKit/Package.swift`:
   ```swift
   .target(name: "ToolFilesharing", dependencies: ["Core", "ToolKit", "DesignSystem"]),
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

3. **Endpoints** als `Endpoint<Antworttyp>` definieren und mit `context.api.send(...)` aufrufen –
   Sitzung und stille Neuanmeldung sind damit automatisch abgedeckt.

4. **Registrieren** in `AppFeature/ToolModules.swift`: `FilesharingToolFactory()` vor den anderen
   Factories eintragen. Fertig – das Web-Modul wird für dieses Tool nicht mehr verwendet.

5. **Katalog** (`ToolKit/ToolCatalog.swift`): Symbol/Reihenfolge anpassen, falls nötig.
   Die `id` (`filesharing`) kommt von dort.
