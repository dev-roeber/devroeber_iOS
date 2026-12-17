# Apple Intelligence für Schaltwerk

Recherche und Entwicklungsplan vom 14. Dezember 2026. ChatGPT (Codex). Dieser Plan beschreibt den geplanten Ausbau. Für U5 gibt es in diesem Stand noch keine Modellaufrufe.

## Empfehlung

Zuerst einen lokalen Wochenrückblick mit Belegen, eine Erklärung der GPS-Qualität und eine Hilfe zur Telemetrie liefern. Alle drei nutzen dieselben geprüften Kennzahlen wie die Oberfläche. Nutzer sollen jeden Satz zu seiner Quelle zurückverfolgen können. Erst anschließend die freie Suche und werkzeugübergreifende Abläufe hinzufügen.

Das Projekt enthält mit `AppleIntelligence/OnDeviceAssistant.swift` bereits die Verfügbarkeitsprüfung und eine strukturierte Diktatauswertung. `App/DevroeberIntents.swift` öffnet Tools und liest Serverstatus. Beide Integrationen lassen sich ausbauen. Die bisherige Zeichenbegrenzung für Transkripte ist kein verlässliches Tokenbudget für Standortverläufe.

## Vier Lieferstufen

| Stufe | Ergebnis | Aufwand | Abnahme |
|---|---|---|---|
| 1 | Lokaler Rückblick, GPS-Hilfe, Telemetrie-Erklärung | Mittel | Deutsch, Quellenlinks, geprüfte Zahlen und vollständige Bedienung ohne KI |
| 2 | Fragen zu Tagen, Wegen, Orten und Vergleichen | Groß | Testfragen mit Zeitwechsel, Doppelnamen, Messlücken und mehrdeutigen Zeiträumen |
| 3 | Siri, Kurzbefehle und Übergabe an andere Werkzeuge | Mittel | Rechte pro Aktion, gesperrtes Gerät, Abbruch und Vorschau geprüft |
| 4 | Optionale längere Berichte, Auswertung der Qualität und Kosten | Groß | Entscheidung anhand gemessener lokaler Grenzen und Datenschutzprüfung |

### Stufe 1 · Kurze, überprüfbare Erklärungen

1. **Tagesüberblick** mit erfassten Wegen, längster Ruhephase und erstem sowie letztem Messpunkt.
2. **Wochenrückblick** mit vergleichbaren Wochentagen und getrennt ausgewiesenen Tagen ohne Daten.
3. **Filter erklären**. Die Differenz zwischen Rohspur und Schätzung mit markierten Ruhebereichen verknüpfen. Keine Behauptung, dass jeder entfernte Meter falsch war.
4. **Messlücken erklären**. Die größte Lücke und betroffene Zeitfenster öffnen. Ursache nur bei bekanntem Diagnosebefund nennen.
5. **Ortsvorschlag erläutern**. Geschäfte im selben Gebäude, Ortsunsicherheit und fehlende Stockwerksinformation berücksichtigen.
6. **Statistik erklären**. Zeitraum, Serverwerte, lokale Bereinigung und unvollständiges laufendes Jahr unterscheiden.
7. **Telemetrie lesen**. Median, p95 und Abdeckung in Alltagssprache übersetzen. Bei wenigen Messungen die Aussagekraft begrenzen.
8. **Abrufdiagnose**. Hohe Antwortzeiten, viele Seiten, große Nutzlast oder fehlendes Journal unterscheiden. Keine unbestätigte Serverursache behaupten.

Beispiel für die Frage „Warum ist meine Strecke heute so groß?“ Die App zeigt Rohstrecke, bereinigte Strecke und Zeitfenster mit Streuung. Sie bietet „Rohspur ansehen“ und „Ruhebereiche anzeigen“ an. Eine bestätigte Ruhephase dient nach Einwilligung als lokaler Korrekturhinweis. Sie löst keine automatische Änderung historischer Serverdaten aus.

### Stufe 2 · Fragen und Vergleiche

9. „Wann war ich zuletzt an diesem Ort?“ mit getrennten Treffern für bestätigte und vorgeschlagene Aufenthalte.
10. „Zeige kurze Hin- und Rückwege“ mit Wendepunkt und Zeitfenster. Eine Route allein belegt keinen Einkauf.
11. „Was war gestern zwischen 16 und 18 Uhr?“ mit Zeitachsenansicht, passenden Abschnitten und Datenlücken.
12. „Wie oft war ich im letzten Quartal unterwegs?“ mit offengelegter Definition einer Fahrt und zusammengeführten Fortsetzungen.
13. „Vergleiche diesen Monat mit dem letzten“ mit gleicher Anzahl abgeschlossener Tage.
14. „Welche Orte sind neu?“ mit Angabe des tatsächlich durchsuchten Archivs.
15. „Welche Strecken wiederholen sich?“ mit lokaler Gruppierung ähnlicher Wege und Vorschau der Zuordnung.
16. „Welche Daten sind auffällig?“ mit Prüfung von GPS-Sprüngen, überlappenden Aufenthalten und fehlenden Messwerten.
17. „Wann war die App langsam?“ mit Navigation zu Zeitfeldern, getrennt nach Hub und direktem API-Abruf.
18. „Was hat sich seit letzter Woche geändert?“ Erst nach Erweiterung der Telemetriehistorie anbieten. Derzeit speichert die App nur 48 Halbstundenfelder.

### Stufe 3 · Systemintegration und andere Werkzeuge

19. Siri öffnet den gewählten Kalendertag in U5. Bei gesperrtem Gerät keine genaue Position vorlesen.
20. Kurzbefehl für einen Wochenbericht mit optional anonymisierter Vorschau.
21. Diktat als persönliche Reisenotiz an einen ausgewählten Aufenthalt hängen. Zuordnung bestätigen lassen.
22. Aus einem Diktat eine Ortsbezeichnung vorschlagen und lokal speichern, nachdem der Nutzer sie geprüft hat.
23. Einen Markdown-Entwurf für Obsidian mit Quellen und ausgelassenen Privatbereichen erzeugen.
24. Eine gekürzte Reisebeschreibung für Filesharing vorbereiten. Export und Freigabe erfordern getrennte Bestätigung.
25. Server-Monitor-Messwerte mit Hub-Antwortzeiten desselben Zeitfensters vergleichen. Korrelation als solche ausweisen.
26. Eine lokale Hilfesuche für die Bedienung von Schaltwerk auf Basis kuratierter, versionsgebundener Texte anbieten.
27. Einen Fehlerbericht aus App-Version, Zeitfenster und technischen Kennzahlen erstellen. Schlüssel, Hosts und Ortsdaten vor dem Teilen ausblenden.
28. Mit App Intents ein bestimmtes Diagramm öffnen. Nur nicht sensible Navigationsziele für Systemvorschläge freigeben.

### Stufe 4 · Optionen mit zusätzlichem Prüfbedarf

29. Reiseberichte mit vom Nutzer ausgewählten Fotos und manuell bestätigten Bildunterschriften.
30. Persönliche Filterkalibrierung anhand freiwillig markierter Ruhephasen und echter Kurzfahrten. Schwellwerte lokal versionieren, mit einer Vorschau vergleichen und jederzeit zurücksetzen.
31. Längere, mehrsprachige Jahresberichte aus bereits geprüften Monatszusammenfassungen zusammensetzen.
32. Apples Private Cloud Compute für lange, ausdrücklich freigegebene und anonymisierte Berichte evaluieren. Vor einem Prototyp Entitlement, Verfügbarkeit, unterstützte Regionen und Freigabetext prüfen. Keine automatische Cloud-Ausweichlösung.

## Technische Umsetzung

1. **Datenvertrag**. Swift bildet einen zeitlich begrenzten Bericht aus TrackQuality, Movement, Journal, FetchMetrics und TelemetrySeries. Pro Kennzahl ID, Quelle, Zeitraum, Einheit, Gültigkeit und Datenabdeckung mitliefern. Fehlende Werte nie als null Kilometer oder störungsfreien Betrieb interpretieren.
2. **Lokales Modell**. In AppleIntelligence einen eigenen Dienst für Berichte ergänzen. SystemLanguageModel.default.availability und supportsLocale vor Verwendung prüfen. Die deterministische Ansicht funktioniert bei ausgeschaltetem Modell, nicht unterstützter Sprache, fehlendem Download, Ablehnung, Abbruch und Offline-Betrieb mit bereits geladenen Daten.
3. **Strukturierte Ausgabe**. Über @Generable und @Guide wenige belegte Kategorien, Kennzahl-IDs und zulässige Folgeaktionen wählen lassen. Swift prüft die IDs und setzt Zahlen, Datumsangaben und Links ein. Eine plausible Struktur ist kein Nachweis sachlicher Richtigkeit. Unbelegte Aussagen entfallen.
4. **Freie Suche**. Ein typisierter Abfrageplan enthält Absicht, Start, Ende und optional eine interne Orts-ID. Swift prüft Grenzen, Zeitzone, Berechtigung und Mehrdeutigkeit. Nur lesende Werkzeuge wie Tagesübersicht, Messqualität und Vergleich registrieren. Keine frei generierten URLs, SQL-Abfragen, Shell-Kommandos oder Dienststeuerung.
5. **Kontext**. Neue Sitzung je Nutzer und Anfrage. Aggregierte Kennzahlen statt Punktlisten. Bei langen Zeiträumen zuerst deterministisch reduzieren, den Tokenbedarf einschließlich Werkzeugdefinitionen prüfen und auf kleinere Abschnitte zurückfallen. Anfragen beim Kontowechsel oder Verlassen abbrechen. Keine automatische Generierung bei jeder Live-Aktualisierung.
6. **UI**. Eine optionale Aktion „Erklären“ neben der Statistik öffnet ein natives Sheet. Chips führen zu den ausgewerteten Messungen. Zeitbereich und Quellen bleiben sichtbar. VoiceOver, große Schrift und reduzierte Transparenz testen.
7. **Datenschutz**. Keine Rohkoordinaten, Schlüssel, URLs, Privatadressen, Kontonamen oder frei eingegebenen Ortsnamen in Diagnoseprotokollen. Fremdtexte als Daten behandeln. Kein dauerhafter Chatverlauf als Voreinstellung. Bei gesperrtem Gerät nur neutrale Dialoge. Keine Weitergabe an U4, externe KI, n8n oder Obsidian ohne eigene Freigabe.

## Abnahmekriterien für den ersten Prototyp

- Jede dargestellte Zahl stimmt mit dem Quellwert bei gleicher Rundung und Einheit überein. Jeder Quellenlink öffnet den richtigen Zeitraum.
- Mindestens 30 deutschsprachige Referenzfragen mit synthetischen Testdaten, darunter Sommerzeit, Schaltjahr, fehlende Monate, Messlücken, zwei Geschäfte im selben Gebäude, GPS-Drift, kurzer Rückweg, widersprüchliche Daten und Anweisungen in Ortsnamen.
- Auf einem unterstützten Gerät Modell an und aus, Download ausstehend und Sprache nicht unterstützt prüfen. Auf einem Gerät ohne Apple Intelligence die gleiche Statistik ohne Textgenerierung testen.
- Antwortzeit bis zur ersten sichtbaren Ausgabe, gesamte Generierungszeit, Fehlerrate und Abbrüche mit Testdaten auswerten. Im Betrieb keine Prompt- oder Ortsprotokolle.
- Kein Schreibzugriff aus dem Modell und keine Übertragung an einen KI-Dienst im lokalen Modus. Vollständig lokale Tests mit bereits geladenem Bericht im Flugmodus.

## Apple-Quellen

- [Foundation Models](https://developer.apple.com/documentation/foundationmodels), [SystemLanguageModel](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel) und [Sprachprüfung](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel/supportslocale(_:))
- [Strukturierte Ausgabe](https://developer.apple.com/documentation/foundationmodels/generating-swift-data-structures-with-guided-generation) und [Werkzeugaufrufe](https://developer.apple.com/documentation/foundationmodels/expanding-generation-with-tool-calling)
- [Lokale Prompts](https://developer.apple.com/documentation/foundationmodels/prompting-an-on-device-foundation-model) und [Kontextfenster](https://developer.apple.com/documentation/foundationmodels/managing-the-context-window)
- [AppEntity](https://developer.apple.com/documentation/appintents/appentity) und [AppShortcutsProvider](https://developer.apple.com/documentation/appintents/appshortcutsprovider)
- [Private Cloud Compute](https://developer.apple.com/documentation/foundationmodels/adding-server-side-intelligence-with-private-cloud-compute)
