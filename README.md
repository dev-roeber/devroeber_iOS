# devroeber iOS

Native iPhone-App für den devroeber-Hub (https://devroeber.de). SwiftUI, iOS 27, Liquid Glass.
Auslieferung ohne Mac: GitHub → GitHub Actions (macOS-Runner) → TestFlight. Details: [docs/AUSLIEFERUNG.md](docs/AUSLIEFERUNG.md)
[Apple Intelligence · Recherche und Entwicklungsplan](docs/APPLE-INTELLIGENCE.md)


[Übergabe von ChatGPT an Claude – U5 und iOS 27](CLAUDE.md)

## Stand v0.1 (Grundgerüst)

- Login mit Benutzername/Passwort (`POST /api/auth/login`), Passwort im Schlüsselbund,
  **stille Neuanmeldung** nach dem 30-Minuten-Timeout (gebremst unter das Server-Limit 5/min).
- Tool-Liste live aus `GET /api/tools` (rollengefiltert), Live-Status aus `GET /api/tools/health`.
- Native Tool-Oberflächen (Sebastians Vorgabe 2026-12-12: keine übernommene WebUI): **Filesharing** nativ
  (Tabs Senden · Empfangen · Postfach wie im Design 5.8: Download-Links, Empfangslinks, empfangene Dateien, Upload in 8-MiB-Stücken) und **ytdl** nativ (Audio/Video,
  Qualität, Playlist, Live-Fortschritt per WebSocket, fertige Dateien teilen, Datei-Browser über `/ytdl/api/files`
  für StorageBox/Downloads/Uploads mit gestreamtem Laden und Teilen, Cookie-Ablauf für Admins aus
  `/ytdl/api/cookies/status`) und **Upscaler** nativ (GPU-PC-Status
  mit Last/VRAM/Temperatur, Foto/Video aus Mediathek oder Dateien, 2×/4×, Modus, Modell, Gesichter, Format/Codec,
  Vorher/Nachher-Vorschau, Pause/Neustart/Löschen, Ergebnis sichern; Fortschritt per Abfrage alle 2 s, der Dienst
  hat keinen WebSocket; HEIC wird vor dem Upload in JPEG umgewandelt) und **Diktat** nativ (Live-Diktat übers
  Mikrofon als PCM 16 kHz über WebSocket `/diktat/ws/live` mit Zwischentext und Pegel, Audiodatei hochladen,
  Aufträge mit Pause/Fortsetzen/Abbrechen, Verlauf mit Suche, Titel/Text bearbeiten, KI-Aufräumen auf dem Server,
  Zusammenfassung auf dem Gerät, Export .md/.txt, Vault nur für Admins, nach einem Live-Diktat direkt „In Obsidian ablegen“ in der Aktionsleiste, Sprecher umbenennen).
- **Server Monitor** nativ (nur Admin, nur über Tailscale): CPU je Kern, RAM, Load, Temperatur, Netzrate,
  Verlauf über 1, 6 oder 24 h für CPU, RAM und Netz (vom Dienst über `charts/*`, Quelle Netdata; ohne Netdata
  nur der Puffer des Dienstes seit dessen Start), Dienste, Container, Prozesse, Schnittstellen, Datenträger. Der Dienst läuft auf dem
  Tailnet-Host `devroeber.example.ts.net:8452`, für den iOS das Hub-Cookie nicht mitschickt; die App setzt
  dort den Cookie-Header mit derselben Sitzung selbst (gleiche Sitzungsdatenbank). Das Terminal ist in der App
  noch nicht eingebaut (braucht Step-up mit Passwort/Passkey).
- Windows-VM und Firefox als Vollbild-Hülle (noVNC) mit Steuerung Starten/Beenden/Neu starten
  (`POST /api/tools/control`, nur Admin, Beenden mit Rückfrage). Glas-Leisten wie Design 8.9: oben links Zurück
  und Route mit Antwortzeit, unten einklappbare Tastenleiste Strg+Alt+Entf, Tastatur, Ablage (sendet den Text der
  iOS-Zwischenablage), Esc, Tab. Die Tasten bedienen die Schaltflächen der noVNC-Oberfläche (`noVNC_*`); fehlen
  sie auf einer Seite, sagt die App das.
- KI-Chat, n8n, Shadowbroker, Browser Runner und PhoneBox: native Status- und Steuerseite (Zustand, Antwortzeit,
  HTTP-Status, Signalweg, Steuerung für Admins, soweit das Dashboard sie kennt; PhoneBox hat keine). Die
  Weboberfläche öffnet nur auf Wunsch („Weboberfläche öffnen“). Beendete Tools zeigt die App grau statt grün.
- Dawarich nativ im Lesemodus. [Live, Kalender und Zeiträume bis zu einem Jahr](docs/U5.md),
  Vollbildkarte mit Zentrierung, GPS-Streckenschätzung, Punktzahl, letzter Punkt und Statistik.
  Das Tagesjournal zeigt Aufenthalte und Wege mit aufklappbaren Details und Kartenausschnitten.
  U5 lädt alle Seiten des Zeitraums und reduziert nur die Kartendarstellung. Persönlicher
  API-Key im Schlüsselbund, Bearer-Zugriff auf points, timeline und stats. Kein GPS-Upload.
- Design „Schaltwerk“ (dunkel, Liquid Glass auf der Steuerebene): Tabs Schaltwerk · Einschübe · Fluss · Suche
  (Suche wie 2.4 mit Bereichen Netze, Tools, Ereignisse, Aktionen; Netze = Abschnitte der Signalwege),
  Profil/Einstellungen als Sheet, Zustände Laden, Offline (letzter Stand), Sitzung abgelaufen, Tailnet getrennt,
  403 und 502 in Web-Modulen und auf allen nativen Tool-Seiten (1.5 „Dienst antwortet nicht“ mit Neuprüfung alle
  15 s laut `/api/tools/health`, 1.6 „Nur für Admins“).
- Einheitlicher Rahmen aller nativen Tool-Seiten und Status-Seiten nach Design Abschnitt 5 (Modul `ToolChrome`):
  Bauteil und Route, Status-Pille, echter Signalweg mit Zonenband, Inhalt, Telemetrie · 24 h und Glas-Aktionsleiste
  mit genau einer Hauptaktion; Signalweg-Info und Dienststeuerung (Admins) im „⋯“-Menü. Die Telemetrie misst die
  App selbst (Antwortzeit aus `/api/tools/health` je 30-min-Feld, nur solange die App geöffnet ist); der Server
  führt keinen Verlauf, leere Felder heißen „keine Daten“.
- Profil im Design (6.1: Verbindung mit Tailnet-Zustand, Darstellung nach iOS-Bedienungshilfen, Mitteilungen
  ab v0.3, lokale Messwerte löschen), Ereignisse (von der App beobachtete Zustandswechsel mit Filter Alle/Warnungen, der Server führt kein Protokoll),
  Querformat mit 58 pt Rand; Tool-Seiten im Querformat zweispaltig wie Design 8.7/8.8 (links Kopf, Signalweg,
  Telemetrie, rechts der Inhalt). Fluss: Pipeline im Querformat waagerecht (8.3), darunter das Lastbild aller
  Tools mit 48 Halbstunden-Feldern (8.5, von der App gemessen; vorher „keine Daten“).
- Netz und Betrieb (Abschnitt 3, aus dem Fluss-Tab): Schaltplan mit einem Netz je Tool-Route, gruppiert nach
  Eingang (J1 öffentlich oder Tailnet), und Inspektor (Antwortzeit, Hops, Weg, „Dienst öffnen“); im Querformat
  Liste links, Inspektor rechts (8.2). Topologie mit den Zonen Internet, Public Edge, Tailnet und Server intern,
  Ports aus der Verdrahtung mit Zustands-LED; im Querformat als Spalten (8.4). Rack (3.2) fehlt, weil die echte
  Hardwareliste fehlt.
- Widget-Erweiterung (Design 7): Status-Widget im Schaltwerk-Stil (klein mit Ring aktiver Tools; mittel mit
  Mini-Platine, je Tool ein Bauteil mit echter Nummer und Zustands-LED; Sperrbildschirm rund, rechteckig und
  einzeilig) mit „Alles im Fluss“ bzw. Zahl gestörter Tools und deren Bauteilen aus `/api/tools/health`; mittel
  zusätzlich Anmeldeprüfungen pro Minute (forward_auth, 5 min, sonst „keine Daten“), Aktualisierung etwa alle 15 Minuten (iOS
  entscheidet den genauen Zeitpunkt). Widget „Einschübe“ (klein, mittel): Heatmap der Antwortzeit über 24 h für
  ytdl, Diktat, KI-Chat, Upscaler, Filesharing (mittel zusätzlich Server Monitor, Windows-VM); das Widget misst
  selbst bei jeder Aktualisierung, unabhängig von der App, und zeigt an, wie viele der 48 Felder schon gemessen
  sind. Widget „Jobs“ (klein, Sperrbildschirm): laufende Aufträge aus ytdl, Diktat und Upscaler. Live-Aktivität für laufende ytdl-Aufträge (Sperrbildschirm, Dynamic Island);
  die App aktualisiert sie nur, solange sie geöffnet ist und Fortschritt empfängt (kein Push). Live-Aktivität für ein
  laufendes Live-Diktat: Dauer, Pegel, letzte Wörter und ein Stopp-Knopf, der die Aufnahme beendet, ohne die App zu
  öffnen. Dank Hintergrundmodus Audio nimmt das Diktat auch bei gesperrtem Bildschirm weiter auf. Das Widget liest die
  Anmeldung aus einer geteilten Schlüsselbund-Gruppe; vorhandene Anmeldedaten übernimmt die App beim ersten Start.
- Diktat-Zusammenfassung auf dem Gerät (Apple Intelligence, nur auf Geräten mit Apple Intelligence) und
  Siri/Kurzbefehle „Serverstatus“, „Link mit ytdl laden“ (startet den Download direkt, auch aus dem Teilen-Menü),
  „Tool öffnen“ (z. B. „Öffne Diktat in devroeber“) und „Laufende Jobs“ (ytdl, Diktat, Upscaler).
- Teilen-Erweiterung „devroeber“ im Teilen-Menü jeder App: Webadresse → ytdl (Video oder MP3); Dateien → Filesharing-Link
  (7 Tage, Link landet in der Zwischenablage); Fotos/Videos → Upscaler (4×, HEIC wird zu JPEG); Audio/Video → Diktat
  (Deutsch, Sprecher erkennen). Anmeldung über die geteilte Schlüsselbund-Gruppe; das Fenster muss bis zum Ende des
  Uploads offen bleiben (Hintergrund-Uploads folgen).
- Keine Serveränderungen nötig.

## Aufbau

```
App/                       @main + Assets (Xcode-Ordner wird automatisch synchronisiert)
Share/                     Teilen-Erweiterung (Target DevroeberShare, de.roeber.devroeber.share), Oberfläche im Paket ShareFeature
Widgets/                   Widget-Erweiterung (Target DevroeberWidgets, de.roeber.devroeber.widgets): Status-Widget, Live-Aktivitäten ytdl und Diktat
Config/                    Shared.xcconfig (Version, Deployment-Target), Info.plist-Ergänzungen, ExportOptions.plist,
                           Devroeber.entitlements (WeatherKit, CloudKit, geteilte Schlüsselbund-Gruppe),
                           Widgets-Info.plist, Widgets.entitlements
                           (Team XAGR3K7XDJ und Bundle-ID de.roeber.devroeber stehen direkt im Xcode-Target)
Packages/DevroeberKit/     gesamte Logik als Swift Package
  Core          API-Client, Login, Keychain, Modelle (UI-frei, unter Linux testbar)
  ToolFilesharing  natives Filesharing (API: /filesharing/api/send|receive/*)
  ToolYtdl      natives ytdl (API: /ytdl/api/jobs, WS /ytdl/ws)
  ToolUpscaler  nativer Upscaler (API: /upscaler/api/uploads|jobs|gpu|pc/status)
  ToolServerMonitor nativer Server Monitor (API: Tailnet :8452 /server/api/v1/*)
  ToolDawarich       natives Dawarich (nur Anzeige, API-Key im Schlüsselbund)
  ShareFeature       Teilen-Erweiterung: Inhalt lesen, an Filesharing/Upscaler/Diktat/ytdl senden
  ToolDiktat    natives Diktat (API: /diktat/api/upload|jobs|dictations, WS /diktat/ws/live)
  ToolKit       ToolModule-Protokoll, Factory, Registry, Tool-Katalog, Verdrahtung je Tool
  ToolChrome    Rahmen jeder Tool-Seite (Kopf, Signalweg, Telemetrie, Aktionsleiste), Dienststeuerung
  DesignSystem  austauschbare Design-Tokens + Bausteine
  WebTools      generisches Web-Modul (WKWebView) + Vollbild-Variante
  AppleIntelligence Sprachmodell auf dem Gerät (Diktat zusammenfassen)
  AppleServices WeatherKit-/CloudKit-Prüfung (Vorbereitung, Apple Karten braucht nichts)
  AppFeature    App-Shell: Login, Tabs, Übersicht, Status, Einstellungen, Suche
ci_scripts/                nur für Xcode Cloud (derzeit nicht genutzt)
.github/workflows/ci.yml          Build + Tests bei PRs und manuell (Linux-Logiktests + iOS-Simulator + Release-Build wie fürs Archiv)
.github/workflows/testflight.yml  Archiv + Upload nach TestFlight bei jedem Push auf main
```

Mehr: [docs/ARCHITEKTUR.md](docs/ARCHITEKTUR.md) · [docs/NEUES-TOOL.md](docs/NEUES-TOOL.md) ·
[docs/AUSLIEFERUNG.md](docs/AUSLIEFERUNG.md)

## Tests

- Stand 2026-12-12: 19 Logiktests (Core, ToolKit) grün unter Linux (Swift 6.2); im iOS-Simulator (Xcode 26.6, GitHub Actions) laufen zusätzlich 3 DesignSystem-Tests (u. a. Schriften geladen), alle grün.

- In Xcode: Schema `Devroeber` → Product › Test (CoreTests, ToolKitTests, DesignSystemTests).
- Ohne Mac (Logik): `docker run --rm -v "$PWD/Packages/DevroeberKit":/pkg -v "$PWD/scripts":/scripts -w /pkg swift:6.2 bash /scripts/linux-test.sh`
