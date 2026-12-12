# devroeber iOS

Native iPhone-App für den devroeber-Hub (https://devroeber.de). SwiftUI, iOS 26, Liquid Glass.
Auslieferung: GitHub → Xcode Cloud → TestFlight.

## Stand v0.1 (Grundgerüst)

- Login mit Benutzername/Passwort (`POST /api/auth/login`), Passwort im Schlüsselbund,
  **stille Neuanmeldung** nach dem 30-Minuten-Timeout (gebremst unter das Server-Limit 5/min).
- Tool-Liste live aus `GET /api/tools` (rollengefiltert), Live-Status aus `GET /api/tools/health`.
- Jedes Tool öffnet sich in der App als Web-Modul mit übernommener Sitzung, Downloads → Teilen-Sheet.
- Windows-VM und Firefox als Vollbild-Hülle (noVNC).
- Tabs: Tools · Status · Einstellungen · Suche (iOS-26-Tab-Bar mit Liquid Glass).
- Keine Serveränderungen nötig.

## Aufbau

```
App/                       @main + Assets (Xcode-Ordner wird automatisch synchronisiert)
Config/                    Shared.xcconfig (Team, Bundle-ID, Version), Info.plist-Ergänzungen
Packages/DevroeberKit/     gesamte Logik als Swift Package
  Core          API-Client, Login, Keychain, Modelle (UI-frei, unter Linux testbar)
  ToolKit       ToolModule-Protokoll, Factory, Registry, Tool-Katalog
  DesignSystem  austauschbare Design-Tokens + Bausteine
  WebTools      generisches Web-Modul (WKWebView) + Vollbild-Variante
  AppFeature    App-Shell: Login, Tabs, Übersicht, Status, Einstellungen, Suche
ci_scripts/                Xcode-Cloud-Skripte
.github/workflows/ci.yml   Kompilier-/Testlauf bei PRs (Linux-Logiktests + iOS-Simulator)
```

Mehr: [docs/ARCHITEKTUR.md](docs/ARCHITEKTUR.md) · [docs/NEUES-TOOL.md](docs/NEUES-TOOL.md) ·
[docs/XCODE-CLOUD.md](docs/XCODE-CLOUD.md)

## Tests

- In Xcode: Schema `Devroeber` → Product › Test (CoreTests, ToolKitTests).
- Ohne Mac (Logik): `docker run --rm -v "$PWD/Packages/DevroeberKit":/pkg -v "$PWD/scripts":/scripts -w /pkg swift:6.2 bash /scripts/linux-test.sh`
