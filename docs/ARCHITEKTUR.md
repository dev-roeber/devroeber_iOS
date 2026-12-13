# Architektur

## Grundidee

Der **Server bestimmt, welche Tools es gibt** (`GET /api/tools`, nach Rolle gefiltert).
Die App entscheidet nur, **wie** ein Tool dargestellt wird:

```
/api/tools ──► ToolCatalog (Symbol, Priorität, Reihenfolge) ──► ToolDescriptor
                                                                   │
                                          ToolRegistry.module(for:)│
                                                                   ▼
                     erste passende ToolModuleFactory  ──►  ToolModule.makeRootView()
                     sonst Fallback: WebToolFactory           (nativ oder Web)
```

Ein neues Tool auf dem Server erscheint dadurch **ohne App-Update** als Web-Modul unter „Weitere“.
Eine native Umsetzung ersetzt das Web-Modul, indem eine Factory vor dem Fallback registriert wird
(`AppFeature/ToolModules.swift`).

## Anmeldung

| Baustein | Aufgabe |
|---|---|
| `APIClient` (actor) | Alle Hub-Requests, Cookie-Sitzung im geteilten Cookie-Speicher |
| `KeychainCredentialStore` | Benutzer/Passwort je Server, nur dieses Gerät, nach erstem Entsperren |
| `LoginThrottle` | max. 3 Logins/Minute in der App; nach HTTP 429 15 Minuten Pause |
| stille Neuanmeldung | 401 → ein Login mit gespeicherten Daten → Request einmal wiederholen; parallele 401er teilen sich einen Login; falsches Passwort → gespeicherte Daten werden gelöscht |
| Web-Module | übernehmen die Cookies; leitet eine Seite auf `/login` um, meldet die App still neu an und lädt das Ziel erneut |

Geplant: Passkey-Login (v0.2, braucht `apple-app-site-association` auf devroeber.de),
Geräte-Token statt Passwort (v0.3, Serveränderung).

## Design „Schaltwerk“

Freigegeben am 2026-12-12 (Canvas-Version 1797115758-14f1, Übergabe in den Projektdateien
`design/schaltwerk-uebergabe.md`).

- `DesignSystem/DesignTokens.swift`: Farben, Abstände, Radien, Bewegung. `Typography.swift`: Inter Tight
  und JetBrains Mono (OFL, im Paket gebündelt, Registrierung beim Start über `SchaltwerkFonts.register()`).
- Bausteine: Status-LED/-Pille, LED-Trio, Bauteil- und Zonen-Tag, Kicker, Heatmap-Streifen, Punktraster-Hintergrund.
- `ToolKit/ToolWiring.swift`: Bauteil, Gruppe, Port und Signalweg je Tool (aus Caddyfile, Stand 2026-12-12).
  Ändert sich die Verdrahtung auf dem Server, muss diese Tabelle nachgezogen werden.
- Glas nur auf Steuerebene (Tab-Bar, Toolbars, Buttons, Sheets); Inhaltskarten sind feste Flächen `#0B1220`.
- Daten, die der Server nicht liefert, zeigt die App als „keine Daten“. Durchsatz: seit 2026-12-13 liefert
  `/api/tools/health` optional `traffic` = Anmeldeprüfungen (forward_auth) der letzten 5 Minuten (ok / Login /
  abgewiesen, je App). Das ist kein Gesamt-Durchsatz aller Caddy-Anfragen: Tools ohne forward_auth fehlen, Caddy-
  Metriken sind ohne root nicht abrufbar. Fehlt das Feld (älterer Server), steht „keine Daten“. Filesharing liefert
  `GET /filesharing/api/quota` (belegt, reserviert, Limit, max. Dateigröße, frei auf dem Datenträger). Den 24-h-Verlauf je Tool
  misst die App selbst (`Core/Telemetry.swift`: Antwortzeit und Ausfälle aus `/api/tools/health` je 30-min-Feld,
  in den UserDefaults); Felder ohne Messung bleiben leer.
- `ToolChrome/ToolPage.swift`: gemeinsamer Rahmen jeder Tool-Seite (Design Abschnitt 5). Kopfzeile aus
  `ToolWiring.route`, eigener Zustand je Tool über `ToolPageStatus` (z. B. „GPU-PC aus“).

## Apple Intelligence und Siri

- Modul `AppleIntelligence` (Framework Foundation Models, Sprachmodell auf dem Gerät, offline): In der
  nativen Diktat-Detailansicht fasst „Zusammenfassen“ den angezeigten Text zu Titel, Zusammenfassung und
  Aufgaben zusammen (im Web-Modul-Fallback weiterhin über das Funkeln-Symbol). Keine Portal-Capability nötig.
  Verfügbarkeit über `SystemLanguageModel.default.availability`; ohne Apple Intelligence (z. B. iPhone
  12 Pro Max) erklärt die App, warum die Funktion fehlt.
- App Intents (im App-Target, `App/DevroeberIntents.swift`): „Serverstatus“ (antwortet in Klartext aus
  `/api/tools/health`) und „Link mit ytdl laden“ (startet direkt einen Auftrag über
  `POST /ytdl/api/jobs`, wahlweise nur Audio). Beide auch in der Kurzbefehle-App und
  über das Teilen-Menü nutzbar. Dazu „Tool öffnen“ (`ToolChoice`-Auswahl der 13 Tools, öffnet die App über
  `AppModel.requestedToolID` direkt auf der Tool-Seite) und „Laufende Jobs“ (zählt aktive Aufträge in ytdl,
  Diktat und Upscaler wie das Jobs-Widget, `JobsSummary.sentence`).

## Widgets und Live-Aktivität

- Target `DevroeberWidgets` (App-Erweiterung, Bundle-ID `de.roeber.devroeber.widgets`, Ordner `Widgets/`), in die
  App eingebettet. Hängt an den Paketprodukten `Core`, `ToolKit` (Bauteil-Nummern aus `ToolWiring`, Zuordnung über
  `ToolCatalog.entry(forName:)`) und `DesignSystem` (Schriften, im Widget beim Start registriert).
- Datenweg: Das Widget meldet sich selbst am Hub an. App und Widget teilen dafür die Schlüsselbund-Gruppe
  `XAGR3K7XDJ.de.roeber.devroeber.shared` (Entitlement `keychain-access-groups`, braucht keine Portal-Capability
  und keine App Group). `KeychainCredentialStore` liest zuerst die Gruppe und kopiert einen alten Eintrag ohne
  Gruppe beim ersten Lesen dorthin.
- Status-Widget: `StatusSnapshot` (Core/WidgetSupport.swift) zählt Tools aus `/api/tools/health`; beendete Tools
  zählen nicht als gestört. Zeitleiste mit nächster Aktualisierung nach 15 Minuten.
- Widget „Einschübe“: eigener 24-h-Verlauf in den UserDefaults der Erweiterung (`TelemetryStore`, ein Messpunkt
  je Aktualisierung von Status- oder Einschübe-Widget). Ohne App Group sieht das Widget die Messwerte der App nicht.
- Widget „Jobs“: `Core/JobsSummary.swift` fragt `/ytdl/api/jobs`, `/diktat/api/jobs` und `/upscaler/api/jobs`
  parallel ab und zählt aktive Zustände; ein Dienst ohne Antwort zählt als „–“, nicht als 0.
- Live-Aktivität: `YtdlActivityAttributes` (Core) und `ToolYtdl/YtdlLiveActivity.swift`. Startet bei einem aktiven
  Lauf, aktualisiert bei jedem `job_update` bzw. Neuladen, endet mit „fertig“ und verschwindet 15 Minuten später.
  Ohne Push-Server läuft die Aktualisierung nur, solange die App aktiv ist.

## Tailnet-Tools

Server Monitor, Windows-VM, Firefox, n8n u. a. sind nur im Tailnet erreichbar. Auf dem iPhone
muss Tailscale laufen. Diese Tools haben eine eigene Anmeldung auf ihrem Host; das Web-Modul
merkt sie sich im WebKit-Speicher.
