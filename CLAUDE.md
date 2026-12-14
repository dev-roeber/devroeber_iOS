## 14. Dezember 2026 · ChatGPT (Codex) nach Build 140

Erweiterte Telemetrie für ToolPage, U5-Statistik, Journalformat und GPS-Filter. Siehe [Messmethoden](docs/U5.md) und [Apple-Intelligence-Plan](docs/APPLE-INTELLIGENCE.md). Der KI-Plan beschreibt künftige Funktionen. U5 sendet keine Standortdaten an ein Sprachmodell. Vor einem weiteren Filterwechsel die synthetischen Tests für Ruhephasen und Wendepunkte prüfen.

## 14. Dezember 2026 · ChatGPT (Codex) nach b439763

Diese Ergänzung ersetzt die Bedienungsbeschreibung von Build 136. Die Mindestversion bleibt iOS 27. Die tatsächliche Buildnummer vergibt GitHub Actions.

- U5 bleibt lesend. Die vier Ansichten teilen Zeitfilter und Daten. Die Statistik zeigt kontoweite Serverwerte. Signalweg, Neuladen und Entfernen des Keys sind im Menü. Zum Aktualisieren lässt sich die Seite herunterziehen.
- Live zeigt die letzte Stunde im Vordergrund mit einer Pause von 30 Sekunden nach jeder Abfrage. Die Quelle ist der Server. Die App fordert keine Standortberechtigung an. Verlaufsgrenzen, GPS-Heuristiken, Testplan und Quellen stehen in [U5](docs/U5.md).
- Die gemeinsame Liquid-Glass-Auswahl liegt im DesignSystem. Navigation, Menüs und Toolbar verwenden native Systemstile. Inhaltskarten, Diagramme und Listen behalten ihre kontrastreichen Flächen.
- Bei der nächsten Geräteprüfung auch große Schrift, reduzierte Transparenz, mehrtägige Aufenthalte, einen langen Zeitraum mit vielen Punkten und Live nach App-Wechsel überprüfen.

# Übergabe von ChatGPT an Claude · 13. Dezember 2026

**ChatGPT (Codex) hat nach dem bisherigen Claude-Stand 447c16a (PR #32) die Arbeiten an U5 und der iOS-Mindestversion übernommen.** Die native Dawarich-Grundlage stammt aus PR #31. Vor dem Fortsetzen bitte den aktuellen Git-Stand sowie die CI-Ergebnisse des jeweiligen Commits prüfen.

## Entscheidungen und Umsetzung

- Der Nutzer hat ausdrücklich iOS 27 als neue Mindestversion gewählt. App, Widget und DevroeberKit verwenden 27.0. Das Manifest behält Swift Tools 6.2 für die Linux-Tests.
- In GitHub Actions wählen CI und TestFlight über `scripts/select-xcode27.sh` ein stabiles Xcode 27. Nur CI benötigt zusätzlich einen iOS-27-Simulator. Der GitHub-Runner `xcode-27` enthält die benötigten SDKs. Die CI baut Release und Testbundle vor dem Simulatorstart, um die Last zu begrenzen. Der erste CI-Versuch auf `macos-26` scheiterte an fehlendem Xcode 27.
- U5 bleibt eine native, lesende Ansicht. Keine neue Standortaufzeichnung, keine Änderung an Server oder Schlüsselbundformat.
- `DawarichTrack.swift` lädt über den Client alle Punktseiten, entfernt doppelte IDs und sortiert nach Messzeit. Für die GPS-Schätzung entfallen Verbindungen über 30 Minuten und Sprünge über 1.200 km/h. Diese Schwellen sind Annahmen von ChatGPT. Die Kartendarstellung verdünnt lange Linien. Alle gültigen Punkte bleiben für die Auswertung im Speicher.
- „Zuletzt“ bezeichnet die letzte gültige Messung des gewählten Zeitraums. „Heute“ und der Kalender verwenden die Gerätezeitzone. 7 und 30 Tage bleiben rollierende Zeiträume.
- Das Tagesjournal verwendet GET /api/v1/timeline von Dawarich 1.19.0. Aufenthalte und Wege lassen sich aufklappen. Die Detailkarte zeigt Messpunkte im Zeitfenster des Eintrags, begrenzt auf den geladenen Zeitraum. Serverstrecke und lokale GPS-Schätzung können voneinander abweichen. Tage werden vom Server nach Kontozeitzone gruppiert.
- `TrackMap.swift` enthält Vollbild, Gesamtspur und Zentrierung auf den letzten Punkt. Beim Wechsel des Zeitraums und beim Entfernen des Keys wird der vorherige Ladevorgang abgebrochen.

## Prüfstand bei der lokalen Übergabe

Swift 6.2 unter Linux, 51 Tests in 12 Suites erfolgreich. Sechs neue U5-Tests prüfen 10.001 Punkte, unvollständige und leere Seiten, Lücken und ungültige Koordinaten, Sommerzeit sowie die Auswahl im Journal. Das iOS-Ziel wurde lokal syntaktisch geprüft. SwiftUI, MapKit und Observation benötigen zusätzlich Xcode. Keine persönlichen Standortdaten im Test.

Für die Geräteprüfung Kalender, Vollbild, sehr lange Spuren, schnellen Zeitraumwechsel, unterschiedliche Zeitzonen und tagesübergreifende Besuche testen. Auch einen Ausfall von /timeline bei funktionierendem /points prüfen.

## Auslieferung

Siehe [Auslieferung](docs/AUSLIEFERUNG.md). Der erfolgreiche TestFlight-Lauf für 447c16a lief über GitHub Actions. Ein Push auf main mit Codeänderungen löst den Upload aus. Die Signierung verwendet cloudverwaltete Zertifikate. Xcode Cloud ist laut Projektstand als Alternative vorbereitet. Keine Schlüssel oder Standortdaten in Logs und Übergaben aufnehmen.
