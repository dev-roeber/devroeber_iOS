# Auslieferung nach TestFlight

Stand: 2026-12-12. Gearbeitet wird ohne Mac: GitHub → GitHub Actions → TestFlight.

## Feste Werte

| | |
|---|---|
| Team | Sebastian Roeber, `XAGR3K7XDJ` |
| Bundle-ID | `de.roeber.devroeber` (direkt im Xcode-Target gesetzt, nicht im xcconfig) |
| App ID (developer.apple.com) | registriert 2026-12-12; Capabilities: Associated Domains (für Passkeys ab v0.2) und In-App Purchase (setzt Apple automatisch) |
| App Store Connect | App „devroeber“, Apple-ID `6846542256`, SKU `devroeber-ios`, Plattform iOS, Sprache Deutsch |
| Version | `MARKETING_VERSION` in `Config/Shared.xcconfig` (derzeit 0.1.0) |
| Build-Nummer | setzt der Workflow: 100 + GitHub-Laufnummer |

## Aktiver Weg: GitHub Actions (`.github/workflows/testflight.yml`)

Läuft bei jedem Push auf `main` (außer reine Doku-Änderungen) und manuell über „Run workflow“:

1. macOS-Runner (`macos-26`) archiviert die App (Release).
2. Signierung automatisch über einen App-Store-Connect-API-Key; die Zertifikate verwaltet Apple.
3. Export mit `Config/ExportOptions.plist` (`app-store-connect`, `destination: upload`) lädt direkt nach TestFlight.
4. Logs liegen als Artefakt `testflight-logs` am Lauf.

### Einmalige Einrichtung

| Schritt | Stand |
|---|---|
| App-Store-Connect-API-Team-Schlüssel, Zugriff **Admin** (Benutzer und Zugriff › Integrationen › App Store Connect API) | offen |
| GitHub-Secrets im Repo: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY` (kompletter Inhalt der .p8 inkl. BEGIN/END-Zeilen) | offen |
| TestFlight › Interne Tests: Gruppe anlegen, Sebastian hinzufügen | offen |

Solange die Secrets fehlen, bricht der Workflow sofort mit „Secret ASC_PRIVATE_KEY fehlt“ ab
(so geschehen beim ersten Lauf am 2026-12-12). Ein vollständiger Lauf mit Signierung und Upload
wurde noch **nicht** durchgeführt.

### Kosten

Privates Repo: Bei GitHub Free sind 2.000 Actions-Minuten/Monat enthalten, macOS-Minuten zählen
10-fach (≈ 200 macOS-Minuten). Gemessen: Build + Tests im Simulator (CI) knapp 2 Minuten.
Dauer eines TestFlight-Laufs noch nicht gemessen.

### Hinweise

- `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO` ist gesetzt, daher keine Export-Compliance-Frage je Build.
- Interne Tester brauchen keine Beta-Review.
- Der API-Key hat Admin-Rechte: wie ein Passwort behandeln, nur als GitHub-Secret ablegen.

## Alternative (nicht eingerichtet): Xcode Cloud

Xcode Cloud lässt sich nur über das Onboarding in Xcode auf einem Mac starten (Report-Navigator ›
Cloud › Get Started). Die App Store Connect API kann Xcode-Cloud-Produkte nicht anlegen. Erst danach
sind Workflows auch im Browser in App Store Connect bearbeitbar. Das Skript `ci_scripts/ci_post_clone.sh`
ist dafür vorbereitet und wird derzeit nicht genutzt. Im Developer-Programm sind 25 Xcode-Cloud-Stunden/Monat enthalten.
