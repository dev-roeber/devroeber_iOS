# devroeber App-Icon · 01 Bauteil U1 (final)

- `AppIcon.appiconset/`: direkt einsetzbar als `App/Assets.xcassets/AppIcon.appiconset` (iOS 18+/26: Standard, Dunkel, Getönt je 1024×1024, ohne Alpha).
- `icon-composer-ebenen/`: flache Ebenen (SVG + PNG) für Apples Icon Composer: 0 Hintergrund, 1 Pins, 2 Chip, 3 d. Glas, Glanz, Schatten und die Variante „Klar“ erzeugt Icon Composer selbst (Icon Composer läuft nur auf dem Mac).
- `svg/`: vollständige Vektor-Icons je Erscheinungsbild, dazu eine Simulation von „Klar“.
- `generator.py`: Generator (Python, ohne Abhängigkeiten). Rendern zu PNG per Playwright/Chromium.

Farben: Grund #05070C, Gold #E2B55A, Cyan #67E8F9, Mint #5EEAD4, Signalrot #FF4D5E (Designsystem Schaltwerk).
