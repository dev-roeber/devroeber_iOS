# TestFlight-Auslieferung

## Weg A (aktiv, ohne Mac): GitHub Actions → TestFlight

`.github/workflows/testflight.yml` baut bei jedem Push auf `main` auf einem GitHub-macOS-Runner,
signiert mit einem App-Store-Connect-API-Key (Apple verwaltet die Zertifikate in der Cloud) und lädt
direkt nach TestFlight hoch. Einmalig nötig:

1. App Store Connect › Benutzer und Zugriff › Integrationen › App Store Connect API › **Team-Schlüssel**
   anlegen, Zugriff **Admin** (für cloud-verwaltete Zertifikate nötig). `.p8` herunterladen (nur einmal möglich),
   Key-ID und Issuer-ID notieren.
2. GitHub › devroeber_iOS › Settings › Secrets and variables › Actions: `ASC_KEY_ID`, `ASC_ISSUER_ID`,
   `ASC_PRIVATE_KEY` (kompletter Inhalt der .p8 inkl. BEGIN/END-Zeilen).
3. TestFlight › Interne Tests › Gruppe anlegen, dich hinzufügen, „Automatische Verteilung“ an.

Kosten: privates Repo, GitHub Free = 2.000 Inklusivminuten/Monat, macOS zählt 10-fach (≈ 200 macOS-Minuten).
Ein TestFlight-Lauf dauert erwartet 6–10 Minuten.

## Weg B (optional, später): Xcode Cloud



Einmalig, ca. 15 Minuten. Werte: Team `XAGR3K7XDJ`, Bundle-ID `de.roeber.devroeber`
(beides direkt im Target gesetzt, nicht im xcconfig – Xcode Cloud verlangt das).

**Wichtig:** Den ersten Workflow kann man nur in Xcode auf dem Mac anlegen. Danach lassen sich Workflows auch in App Store Connect im Browser bearbeiten.

## 1. App-ID anlegen (developer.apple.com) – erledigt 2026-12-12

Certificates, Identifiers & Profiles → Identifiers → **+** → App IDs → App →
Beschreibung „devroeber“, Bundle ID **explizit** `de.roeber.devroeber` → Continue → Register.
Capabilities vorerst keine. (Associated Domains für Passkeys kommt in v0.2.)

## 2. App in App Store Connect anlegen – erledigt (Apple-ID 6846542256)

Apps → **+** → Neue App → Plattform iOS, Name z. B. „devroeber“ (muss im App Store eindeutig sein,
sonst „devroeber Hub“), Sprache Deutsch, Bundle-ID `de.roeber.devroeber`, SKU `devroeber-ios`,
Zugriff: Voller Zugriff → Erstellen.

## 3. Projekt in Xcode öffnen (Mac, Xcode 26)

1. Repo klonen, Branch mit dem Grundgerüst auschecken (nach dem Merge: `main`).
2. `Devroeber.xcodeproj` öffnen. Xcode löst das lokale Paket `DevroeberKit` selbst auf.
3. Target „Devroeber“ → Signing & Capabilities: Team sollte „XAGR3K7XDJ“ zeigen,
   „Automatically manage signing“ an. Einmal auf dein iPhone bauen (⌘R) ist optional, aber ein guter Test.

## 4. Xcode-Cloud-Workflow anlegen

1. In Xcode: Report-Navigator (⌘9) → **Cloud** → „Get Started“ (bzw. Product → Xcode Cloud → Create Workflow).
2. Produkt **Devroeber** wählen → Workflow bearbeiten:
   - **Start Conditions:** Branch Changes → Branch `main` (optional zusätzlich Pull Requests).
   - **Environment:** Xcode „Latest Release“, macOS „Latest“.
   - **Actions:** Archive → Plattform iOS → Distribution Preparation **TestFlight (Internal Testing Only)**.
     Optional zusätzlich: Test → Schema Devroeber → Simulator iPhone.
   - **Post-Actions:** TestFlight Internal Testing → Gruppe auswählen/anlegen (z. B. „Ich“).
3. **GitHub-Zugriff gewähren:** Xcode leitet zu GitHub; die Xcode-Cloud-App für
   `dev-roeber/devroeber_iOS` freigeben (bei LH2GPX schon für ein anderes Repo erteilt – hier
   das neue Repo zusätzlich auswählen).
4. Ersten Build starten. Signing-Zertifikate verwaltet Xcode Cloud selbst.

## 5. Aufs iPhone

TestFlight-App auf dem iPhone → Build installieren. Jeder Push auf `main` erzeugt danach
automatisch einen neuen TestFlight-Build; die Build-Nummer setzt Xcode Cloud selbst.

## Hinweise

- `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO` ist gesetzt → keine Export-Compliance-Frage je Build.
- Interne Tester brauchen keine Beta-Review.
- Xcode Cloud: 25 Compute-Stunden/Monat sind im Developer-Programm enthalten.
