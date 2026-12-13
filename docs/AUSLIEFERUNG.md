# Auslieferung nach TestFlight

Stand: 2026-12-12. Gearbeitet wird ohne Mac: GitHub → GitHub Actions → TestFlight.

## Feste Werte

| | |
|---|---|
| Team | Sebastian Roeber, `XAGR3K7XDJ` |
| Bundle-ID | `de.roeber.devroeber` (direkt im Xcode-Target gesetzt, nicht im xcconfig); Widget-Erweiterung `de.roeber.devroeber.widgets` |
| App ID (developer.apple.com) | registriert 2026-12-12; Capabilities: Associated Domains (für Passkeys ab v0.2) und In-App Purchase (setzt Apple automatisch). seit 2026-12-12 zusätzlich iCloud (CloudKit, Container `iCloud.de.roeber.devroeber`) und WeatherKit (Capabilities + App Services), siehe „Apple-Dienste“ unten |
| Entitlements | `Config/Devroeber.entitlements` (WeatherKit, CloudKit-Container `iCloud.de.roeber.devroeber`) |
| App Store Connect | App „devroeber“, Apple-ID `6846542256`, SKU `devroeber-ios`, Plattform iOS, Sprache Deutsch |
| Version | `MARKETING_VERSION` in `Config/Shared.xcconfig` (derzeit 0.1.0) |
| Build-Nummer | setzt der Workflow: 100 + GitHub-Laufnummer |

## Aktiver Weg: GitHub Actions (`.github/workflows/testflight.yml`)

Läuft bei jedem Push auf `main` (außer reine Doku-Änderungen) und manuell über „Run workflow“:

1. macOS-Runner (`xcode-27`, Xcode 27.2, iOS-27-SDK) archiviert die App (Release), dabei nur ad hoc signiert (`CODE_SIGN_IDENTITY=-`).
   Grund: Automatisches Signieren beim Archivieren legte auf jedem frischen Runner ein neues
   „Apple Development“-Zertifikat an; am 2026-12-13 war Apples Höchstzahl erreicht (Läufe 13/14 gescheitert).
2. Die echte Signatur (Apple Distribution) setzt der Export über einen App-Store-Connect-API-Key;
   die Zertifikate verwaltet Apple (cloud-verwaltet). Erster Lauf so: Lauf 15, Build 0.1.0 (115).
3. Export mit `Config/ExportOptions.plist` (`app-store-connect`, `destination: upload`) lädt direkt nach TestFlight.
4. Logs liegen als Artefakt `testflight-logs` am Lauf.

### Einmalige Einrichtung

| Schritt | Stand |
|---|---|
| App-Store-Connect-API-Team-Schlüssel „github-actions-devroeber“, Zugriff **Admin** (Benutzer und Zugriff › Integrationen › App Store Connect API) | erledigt 2026-12-12 |
| GitHub-Secrets im Repo: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY` (kompletter Inhalt der .p8 inkl. BEGIN/END-Zeilen) | erledigt 2026-12-12 |
| TestFlight › Interne Tests: Gruppe „Ich“ mit automatischer Verteilung, Sebastian als Tester | erledigt 2026-12-12 |

Fehlen die Secrets, bricht der Workflow sofort mit „Secret ASC_PRIVATE_KEY fehlt“ ab
(so geschehen beim ersten Lauf am 2026-12-12, vor dem Anlegen der Secrets).

Erster vollständiger Lauf: 2026-12-12, Build **0.1.0 (102)** signiert und nach TestFlight hochgeladen
(Lauf 49029553494, Dauer ca. 2,5 Minuten, Xcode 26.6 / iOS-26.5-SDK).

**iOS 27 (Vorgabe Sebastian, 13.12.2026: die App soll auch für iOS 27 sein):** CI und TestFlight laufen
seit dem 13.12.2026 auf dem GitHub-Runner `xcode-27` (macOS 27) mit fest gewähltem Xcode 27.2 und dem
iOS-27-SDK. Die Mindestversion der App bleibt iOS 26.0. Die Simulator-Tests in der CI laufen auf iOS 27.
Damit ist auch die Frist erfüllt: Laut Upload-Warnung von App Store Connect müssen Uploads ab April 2027
mit dem iOS-27-SDK gebaut sein. Vorher (bis Build 135) wurde mit `macos-26` und Xcode 26.6 gebaut.

Hinweis zum Schlüssel: Ein Team-Schlüssel gilt für alle Apps des Teams (auch LH2GPX); die Rolle
lässt sich nachträglich nicht ändern, nur durch einen neuen Schlüssel ersetzen.

### Kosten

Das Repo ist seit 2026-12-13 öffentlich: Standard-Runner (auch macOS) kosten dort keine Actions-Minuten.
Vorher (privat, GitHub Free) waren 2.000 Minuten/Monat enthalten, macOS zählte 10-fach (≈ 200 macOS-Minuten);
die waren im Dezember 2026 aufgebraucht. Gemessen: Build + Tests im Simulator (CI) knapp 2 Minuten,
TestFlight-Lauf (Archiv + Upload) ca. 2,5 Minuten.

### Absicherung als öffentliches Repo (Stand 2026-12-13)

- Vor dem Umschalten geprüft: gitleaks 8.24.3 und trufflehog 3.90.6 über alle Commits, Branches und PR-Refs,
  keine Secrets gefunden. Schlüssel liegen nur in GitHub Secrets.
- Fork-PRs bekommen keine Secrets (`pull_request`, kein `pull_request_target`); Workflows aus Forks laufen erst
  nach Freigabe (Einstellung „Require approval for all external contributors“).
- Beide Workflows laufen mit `permissions: contents: read`.
- Secret scanning und Push protection sind an; Ruleset „main-schutz“ verbietet Löschen und Force-Push auf `main`.
- Beispieladressen in Tests und README sind Platzhalter (`devroeber.example.ts.net`, `100.64.0.10`). Ältere Commits
  enthalten noch die echten Tailnet-Adressen; die sind nur im Tailnet erreichbar.

### Hinweise

- `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO` ist gesetzt, daher keine Export-Compliance-Frage je Build.
- Interne Tester brauchen keine Beta-Review.
- Der API-Key hat Admin-Rechte: wie ein Passwort behandeln, nur als GitHub-Secret ablegen.

## Apple-Dienste: WeatherKit, CloudKit, Apple Karten

Die App ist vorbereitet: `Config/Devroeber.entitlements` und Modul
`AppleServices` mit einer Prüfung unter Einstellungen › Apple-Dienste.

| Dienst | In der App | Im Developer-Portal nötig | Stand Portal |
|---|---|---|---|
| WeatherKit | Entitlement `com.apple.developer.weatherkit` | App ID `de.roeber.devroeber`: WeatherKit unter **Capabilities** und unter **App Services** | erledigt 2026-12-12 |
| CloudKit | `icloud-services: CloudKit`, Container `iCloud.de.roeber.devroeber` | iCloud-Container `iCloud.de.roeber.devroeber` anlegen; App ID: iCloud (CloudKit) an und Container zuweisen | erledigt 2026-12-12 |
| Apple Karten | nichts (MapKit in SwiftUI braucht kein Entitlement) | nichts | – |
| Widget-Erweiterung | Target `DevroeberWidgets`, `keychain-access-groups` (geteilte Gruppe, auch in der App) | App ID `de.roeber.devroeber.widgets`; Schlüsselbund-Gruppen brauchen keine Capability. Die Cloud-Signierung beim Export hat die Erweiterung ohne Portal-Schritt signiert | erledigt 2026-12-13, Build 0.1.0 (125) mit Widget auf dem iPhone |

**Reihenfolge (gilt für jede neue Capability):** Erst Portal einrichten, dann nach `main` mergen. Fehlen die Capabilities an der App ID,
scheitert der TestFlight-Lauf an der Signierung, weil das Profil die Entitlements nicht abdeckt. Die
Cloud-Signierung (`-allowProvisioningUpdates`) erzeugt das Profil danach selbst neu.

Hinweise: WeatherKit kann nach dem Einschalten bis ca. 30 Minuten brauchen, bis Abrufe klappen. Enthalten
sind 500.000 Abrufe/Monat im Developer-Programm. Wer Wetterdaten anzeigt, muss die Apple-Weather-Quelle
(Logo + Link zu den rechtlichen Hinweisen, über `WeatherService.shared.attribution`) einblenden.
Der CloudKit-Container lässt sich nach dem Anlegen nicht mehr löschen.

## Alternative (nicht eingerichtet): Xcode Cloud

Xcode Cloud lässt sich nur über das Onboarding in Xcode auf einem Mac starten (Report-Navigator ›
Cloud › Get Started). Die App Store Connect API kann Xcode-Cloud-Produkte nicht anlegen. Erst danach
sind Workflows auch im Browser in App Store Connect bearbeitbar. Das Skript `ci_scripts/ci_post_clone.sh`
ist dafür vorbereitet und wird derzeit nicht genutzt. Im Developer-Programm sind 25 Xcode-Cloud-Stunden/Monat enthalten.
