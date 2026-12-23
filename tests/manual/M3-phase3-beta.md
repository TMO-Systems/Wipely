# Manuelle Test-Checkliste — Phase 3 Beta

Stand: 2026-11 · Phase-3-Abschluss (M3.8), aktualisiert für 1.0.4 + macOS 27

Diese Liste wird bei jedem Phase-3-Release und vor jedem Beta-Test durchgelaufen. Jede Checkbox = ein Verhalten, das ohne Tools sichtbar/hörbar verifiziert werden kann.

**Vor dem Lauf:**
- Xcode `Product → Clean Build Folder`
- Dann `Product → Run` (Debug-Build)
- Fenster sichtbar, kein Crash in den ersten 10 Sekunden

---

## Setup-Reset (wenn Onboarding erneut getestet werden soll)

```bash
# Debug-Build (Bundle-ID …Wipely.dev):
defaults delete de.jeskekox.Wipely.dev
# Release-Build:
defaults delete de.jeskekox.Wipely
```

Danach Wipely neu starten — Onboarding läuft von Anfang an, UserDefaults sind leer.

---

## 1. M1.0 — MacBook-Gate (weiterhin gültig in Phase 3)

- [ ] App öffnet sich auf MacBook Air M4 ohne Alert
- [ ] Bundle-ID stimmt: Debug `de.jeskekox.Wipely.dev`, Release `de.jeskekox.Wipely` (Xcode → Target → General)
- [ ] Entitlements stimmen mit der dokumentierten Entscheidung überein:
  - Debug: App Sandbox AN (`Wipely.entitlements`)
  - Release: App Sandbox AUS, Hardened Runtime AN (`Wipely-Release.entitlements`, Grund: Sparkle; Neubewertung bei 1.1/2.0)
  - Prüfen am gebauten Release-Build: `codesign -d --entitlements - Wipely.app`
- [ ] Netzwerk nur wie in `docs/PRIVACY.md` beschrieben: Sparkle-Update-Check (abschaltbar in Settings). Sonst keine Verbindungen (z. B. Little Snitch / `nettop` beobachten)

## 2. M1.2/M3.2 — Onboarding-Wizard

- [ ] Nach `defaults delete` → Willkommen-Step erscheint
- [ ] Willkommen-Schritt hat großzügiges Layout, kein abgeschnittener Text
- [ ] "Weiter" ist klickbar
- [ ] Permission-Step erscheint, "Weiter" ist DEAKTIVIERT
- [ ] "Systemeinstellungen öffnen" bringt Systemeinstellungen + Finder parallel
- [ ] Accessibility-Freigabe setzen → "Berechtigung erteilt" erscheint automatisch
- [ ] "Weiter" wird aktiv → Autostart-Step
- [ ] Autostart-Toggle umlegbar (ohne Fehlermeldung)
- [ ] "Weiter" → Bereit-Step mit "Los geht's"-Button
- [ ] "Los geht's" → MainWindow erscheint, Onboarding weg
- [ ] Zweiter App-Start zeigt Onboarding NICHT mehr

## 3. M1.3 — Hauptfenster + Preset-Auswahl

- [ ] Zwei Preset-Karten: Schnellreinigung + Rundum-Pflege, beide sichtbar
- [ ] Start-Button ist Mint, groß, klickbar
- [ ] Preset-Auswahl wechselt per Klick, Rahmen wird Mint
- [ ] Debug-Panel sichtbar (Mini / Display / FullClean-Buttons)

## 4. M1.4 — InputBlocker

- [ ] Debug-Mini-Reinigung → Tastatur + Trackpad gesperrt für 5 Sekunden
- [ ] Externe Bluetooth-Maus wird auch gesperrt (erwartet — M1.4-Finale-Entscheidung)
- [ ] Nach 5 Sekunden: alles wieder normal

## 5. M1.5/M3.7 — Overlay + Material-Hintergrund

- [ ] QuickClean starten → echter Fullscreen, Menüleiste + Dock weg
- [ ] Hintergrund ist Material-Blur (Liquid Glass, macOS 26 und 27)
- [ ] Countdown groß, Mint, monospaced, zentriert
- [ ] „Reinigung läuft"-Text unter Countdown
- [ ] Unlock-Hinweis "Ladekabel kurz ab- und wieder anstecken" ganz unten

## 6. M1.7 — Session-Persistenz

- [ ] Reinigung zu Ende laufen lassen → App beenden
- [ ] App neu starten → Debug-Log zeigt korrekte Session-Anzahl (`WipelyLogger.persistence`)

## 7. M1.8 — Power-Button-Notfall-Exit

- [ ] Während Reinigung Power-Button 3 Sekunden drücken → macOS zeigt Shutdown-Dialog, App beendet (Notfall-Pfad funktioniert)

## 8. M2.1/M2.2 — FullClean + Display-Phase

- [ ] Rundum-Pflege starten → Phase 1 (Tastatur): Material-Hintergrund, Countdown, Tipp „Leicht angefeuchtetes Mikrofasertuch…"
- [ ] Phase 2 (Trackpad): Tipp wechselt zu „Trockenes oder nur sehr leicht feuchtes Tuch…"
- [ ] Phase 3 (Display): Hintergrund wird pechschwarz + Software-Dim (Helligkeit sichtbar runter)
- [ ] VoiceOver an → Phase-Wechsel wird angesagt („Phase 1 von 3: Tastatur reinigen")
- [ ] Timer natürlich durchlaufen → Abschluss-Moment erscheint, Helligkeit kehrt sofort zurück

## 9. M2.3 — Ladekabel-Zyklus

- [ ] Reinigung starten mit angestecktem Ladekabel
- [ ] Kabel kurz abziehen + wiedereinstecken (innerhalb 5s) → Reinigung bricht ab
- [ ] KEIN Abschluss-Moment erscheint (weil Abbruch, kein abgeschlossenes Ritual)
- [ ] Nach Abbruch: Settings ändern → Ladekabel-Zyklus deaktivieren → Reinigung starten → Kabel wackeln → Reinigung läuft weiter (Settings respektiert)

## 10. M3.1 — Settings

- [ ] ⌘, öffnet Settings-Fenster
- [ ] Timer-Ablauf steht auf „Immer aktiv" (nicht toggelbar)
- [ ] Ladekabel-Zyklus als Toggle umlegbar
- [ ] Autostart-Toggle umlegbar
- [ ] Bei aktiviertem Autostart: Hinweistext erscheint
- [ ] Barrierefreiheit-Sektion sichtbar mit WCAG 2.2 AA-Statement + AAA-Roadmap

## 11. M3.4 — Abschluss-Moment

- [ ] Debug-Mini-Reinigung (5s) durchlaufen lassen → mittig erscheint Glas-Panel
- [ ] Mint-Häkchen, „Gereinigt.", „Session N" mit richtiger Zahl
- [ ] Nach ~2.5s sanftes Ausblenden
- [ ] VoiceOver an → "Reinigung abgeschlossen. Session N." wird angesagt
- [ ] Reduce-Motion an → Panel ploppt rein statt zu sliden

## 12. M3.5 — Jahresrückblick

- [ ] `forceShow`-Hook via Debug-Button triggern (oder Datum manipulieren)
- [ ] Sheet öffnet sich mit „Dein Wipely-Jahr 2024"
- [ ] 4 Stats-Zeilen sichtbar: Reinigungen, Gesamtzeit, Lieblings-Modus, längste Session
- [ ] Teilen-Button öffnet System-Share-Sheet mit PNG-Preview
- [ ] „Schließen" dismisst das Sheet
- [ ] Sheet öffnet sich NICHT beim nächsten App-Start (Flag gesetzt)

## 13. M3.6 — Lokalisierung DE + EN

- [ ] System-Sprache auf Englisch umstellen → App neu starten
- [ ] Onboarding: alle 4 Steps englisch
- [ ] MainWindow: „Start cleaning", „Quick clean", „Full care"
- [ ] Settings: „Settings", „Unlock methods", „Launch & Quit", „Accessibility"
- [ ] Overlay-Countdown: „%lld seconds remaining"
- [ ] Completion Moment: „Cleaned.", „Session N"
- [ ] Year-in-Review: „Cleanings", „Total time", „Favorite mode", „Longest session"
- [ ] MacBook-only-Alert (bei Simulation `WIPELY_SIMULATE_DEVICE=macmini`): englische Variante
- [ ] System zurück auf Deutsch → App wieder deutsch

## 14. M3.7 — WCAG 2.2 AA Sweep

- [ ] **VoiceOver-Walkthrough:** ⌘F5 → durch Onboarding, MainWindow, Settings, FullClean, YearInReview navigieren. Jedes Element hat sprechendes Label.
- [ ] **Dynamic Type AX5:** Systemeinstellungen → Anzeige → Textgröße auf Maximum. Keine Abschnitte, keine Karten brechen, Countdown bleibt lesbar.
- [ ] **Reduce Transparency:** Systemeinstellungen → Bedienungshilfen → Anzeige → „Transparenz reduzieren". Overlays werden solide Schwarz, Text bleibt klar.
- [ ] **Reduce Motion:** Systemeinstellungen → Bedienungshilfen → Anzeige → „Bewegung reduzieren". Overlay-Transition + Completion-Moment fade ohne Slide.
- [ ] **Increase Contrast:** Systemeinstellungen → Bedienungshilfen → Anzeige → „Kontrast erhöhen". UI bleibt lesbar, Rahmen um Karten deutlich.
- [ ] **Software-Dim:** Display-Phase starten (Debug-Display (10s)) → Bildschirm dimmt sichtbar runter. Nach Ende wieder normal.
- [ ] **Keyboard-Only-Navigation:** Ohne Maus nur mit Tab/Space/Enter durch MainWindow + Settings navigieren. Onboarding mit Pfeiltasten/Return.

---

## 15. macOS-27-Kompatibilität (Stand 2026-11)

Zusätzlich zu allem oben auf einem Mac mit macOS 27 durchlaufen — und idealerweise einmal auf macOS 26, weil das Deployment-Target 26.0 ist.

- [ ] App startet ohne Crash, Onboarding erscheint (Build/Start sind automatisch geprüft, Rest nur am Gerät)
- [ ] Bedienungshilfen-Freigabe: Wipely erscheint in Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen und lässt sich aktivieren; „Berechtigung erteilt" erscheint automatisch
- [ ] Eingabesperre greift unter macOS 27 (Debug-Mini): Tastatur + Trackpad 5 s gesperrt, danach normal
- [ ] Vollbild-Overlay: Menüleiste + Dock weg, Cursor-Verhalten notieren (bekannte Limitierung: Cursor nicht ausblendbar)
- [ ] Touch-ID-Unlock funktioniert
- [ ] Ladekabel-Zyklus-Unlock funktioniert
- [ ] Power-Button-Notausgang funktioniert (Abschnitt 7)
- [ ] Sparkle: Menü → „Nach Updates suchen…" läuft ohne Fehler durch (Release-Build, Sparkle 2.11.0)
- [ ] Autostart-Toggle (Login-Item) lässt sich setzen und löschen
- [ ] Bestehende Reinigungs-Historie bleibt nach Update auf diesen Stand erhalten

---

## Automatisierte Tests (Stand M3.8)

- **Unit-Tests:** 207 Tests, 0 Failures (Stand 2026-11-25, macOS 27.2.1 / Xcode 27.2, ohne Compiler-Warnungen) (siehe `xcodebuild test -only-testing:WipelyTests`)
- **UI-Tests:** bewusst minimal in Phase 3, volle Abdeckung erst in Phase 4 (blockiert durch XCUITest + AX-Permission-Setup). Die manuelle Checkliste oben deckt die UX-Kritischkeit ab.

## Performance-Spot-Checks

- [ ] App-Launch < 2s (Activity Monitor bei Cold-Start)
- [ ] Keine Memory-Leaks nach 5 Reinigungen (Xcode Memory Graph: `MainWindowViewModel` referenziert einmalig)
- [ ] Keine CPU-Spikes im Idle-State (< 1 % in Activity Monitor, App im Hintergrund)

---

## Freigabe-Regel

Alle **nicht-optionalen** Checkboxen abgehakt → Phase-3-Release kann raus. Einzelne offene Punkte in GitHub-Issues festhalten (später, nach Remote-Push in Phase 4).

**Nicht-Ziel für Phase-3:** Voice Control + Switch Control Vollständigkeit — bleibt als Phase-5-Backlog-Item offen, Grundstruktur ist aber mit VoiceOver-Labels + sauberen `accessibilityElement`-Trees bereits vorhanden.
