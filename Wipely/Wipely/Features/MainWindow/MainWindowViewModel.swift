//
//  MainWindowViewModel.swift
//  Wipely › Features › MainWindow
//
//  ViewModel des Hauptfensters. In M1.5 wird der Mint-Start-Button endlich
//  scharf: startCleaning() aktiviert InputBlocker, öffnet das Liquid-Glass-
//  Overlay und startet den Countdown. Nach Timer-Ablauf räumt alles
//  automatisch auf.
//
//  ORCHESTRIERUNG
//  Der MainWindowViewModel besitzt drei Sub-Komponenten:
//    - inputBlocker        (Core): blockt Events
//    - overlayController   (Features): zeigt/versteckt Overlay-Fenster
//    - quickCleanViewModel (Features): Timer-Logik + Observable State
//
//  Wir orchestrieren sie hier zentral, statt sie sich gegenseitig kennen
//  zu lassen. Das hält die Einzelkomponenten klein und testbar.
//

import Foundation
import os
// AppKit für NSApp (Fullscreen-Toggle auf dem MainWindow)
import AppKit


@MainActor
@Observable
final class MainWindowViewModel {

    // MARK: Observable State

    /// Aktuell ausgewählter Preset. Wird vom MainWindowView aus der SwiftData-
    /// Query befüllt, sobald Presets geladen sind. Nil heißt „noch nicht
    /// bereit" — Start-Button bleibt dann disabled.
    var selectedPreset: UserPreset?

    /// Ob der Start-Button gedrückt werden darf. Automatisch false während
    /// laufender Reinigung, true sonst.
    private(set) var canStart: Bool = true


    // MARK: Dependencies

    private let inputBlocker: InputBlocking
    private let sleepInhibitor: SleepInhibiting
    private let powerSourceMonitor: PowerSourceMonitoring
    private let displayDimmer: DisplayDimming
    let quickCleanViewModel: QuickCleanViewModel
    let fullCleanViewModel: FullCleanViewModel
    let infiniteCleanViewModel: InfiniteCleanViewModel
    let completionMomentViewModel: CompletionMomentViewModel

    /// App-Settings (nil bis configure() aufgerufen wurde). Bestimmt,
    /// welche Unlock-Methoden während der Reinigung aktiv sind.
    private var settings: AppSettings?

    /// Tracker, welcher Cleaning-Modus gerade aktiv ist (für Session-Log
    /// + View-Switch). `none` zwischen Reinigungen.
    enum CleaningMode {
        case none
        case quickClean
        case fullClean
        case infinite
    }
    private(set) var currentMode: CleaningMode = .none

    /// Wird NACH der Init von außen über configure() gesetzt, weil der
    /// ModelContext erst aus dem SwiftUI-Environment verfügbar ist. Bleibt
    /// nil in Tests, die den Store nicht brauchen.
    private var sessionStore: SessionStoring?

    /// Badge-Unlock-Notifier, durchgereicht aus dem Environment. Wird in
    /// `cleanupAfterCleaning` nach jeder erfolgreichen Reinigung getriggert,
    /// damit ein Toast im MainWindow erscheint, sobald ein neues Badge
    /// dazukommt. Nil = kein Toast (z.B. in Tests).
    private var badgeNotifier: BadgeUnlockNotifier?

    /// Ob aktuell eine Reinigung läuft — View zeigt dann den Overlay-Layer.
    var isCleaningActive: Bool {
        quickCleanViewModel.state == .running
            || fullCleanViewModel.state == .running
            || infiniteCleanViewModel.state == .running
    }

    /// Welcher Overlay-Style aktuell gezeigt werden soll. Wird vom View
    /// beobachtet und entscheidet zwischen LiquidGlass- und BlackOverlay.
    /// Default `.liquidGlass` für normale Reinigung. `.pureBlack` wird
    /// gesetzt, wenn die Display-Phase läuft (M2.2 FullClean, M2.1 Debug).
    var overlayMode: OverlayMode = .liquidGlass


    // MARK: Init

    init(
        inputBlocker: InputBlocking? = nil,
        sleepInhibitor: SleepInhibiting? = nil,
        powerSourceMonitor: PowerSourceMonitoring? = nil,
        displayDimmer: DisplayDimming? = nil,
        sessionStore: SessionStoring? = nil,
        quickCleanViewModel: QuickCleanViewModel? = nil,
        fullCleanViewModel: FullCleanViewModel? = nil,
        infiniteCleanViewModel: InfiniteCleanViewModel? = nil,
        completionMomentViewModel: CompletionMomentViewModel? = nil
    ) {
        self.inputBlocker = inputBlocker ?? SystemInputBlocker()
        self.sleepInhibitor = sleepInhibitor ?? SystemSleepInhibitor()
        self.powerSourceMonitor = powerSourceMonitor ?? SystemPowerSourceMonitor()
        self.displayDimmer = displayDimmer ?? SystemDisplayDimmer()
        self.sessionStore = sessionStore
        self.quickCleanViewModel = quickCleanViewModel ?? QuickCleanViewModel()
        self.fullCleanViewModel = fullCleanViewModel ?? FullCleanViewModel()
        self.infiniteCleanViewModel = infiniteCleanViewModel ?? InfiniteCleanViewModel()
        self.completionMomentViewModel = completionMomentViewModel ?? CompletionMomentViewModel()
    }

    /// Wird von MainWindowView.onAppear aufgerufen — dort holen wir den
    /// ModelContext und AppSettings aus dem SwiftUI-Environment und geben
    /// sie uns hier rein. Trennung von init/configure, weil beide vor
    /// dem View-Rendering noch nicht verfügbar sind.
    func configure(sessionStore: SessionStoring, settings: AppSettings, badgeNotifier: BadgeUnlockNotifier? = nil) {
        self.sessionStore = sessionStore
        self.settings = settings
        self.badgeNotifier = badgeNotifier

        // Diagnose: Anzahl existierender Sessions loggen. Hilft beim manuellen
        // Test, die Persistenz über App-Neustarts hinweg zu verifizieren.
        do {
            let sessions = try sessionStore.fetchAll()
            WipelyLogger.persistence.info(
                "Session-Log enthält \(sessions.count, privacy: .public) Einträge"
            )
        } catch {
            WipelyLogger.persistence.error(
                "Session-Count beim Start fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
        }
    }


    // MARK: Public Intent Handler

    /// Zentrale Einstiegs-Funktion vom Mint-Haupt-Start-Button aus.
    /// Dispatch basiert auf dem aktuell ausgewählten Preset.
    func startCleaning() {
        guard canStart, let preset = selectedPreset else { return }
        runPreset(preset)
    }

    /// Startet den übergebenen Preset. Dispatched intern:
    ///   - 1 Phase                     → QuickClean-Pfad (einfacher Timer)
    ///   - 2+ Phasen oder Display-only → FullClean-Pfad mit Phasen-Sequenz
    ///
    /// Beide Pfade respektieren den Phase-Kind der jeweiligen Phase für die
    /// Overlay-Darstellung (Display-Kind → pure black + Gamma-Dim).
    func runPreset(_ preset: UserPreset) {
        guard canStart else { return }
        let plans = preset.sortedPhases.map {
            PhasePlan(kind: $0.kind, duration: $0.duration)
        }
        guard !plans.isEmpty else {
            WipelyLogger.ui.error("Preset \(preset.name, privacy: .public) hat keine Phasen — Start ignoriert")
            return
        }

        if plans.count == 1 {
            startQuickClean(plan: plans[0], presetName: preset.name)
        } else {
            startFullClean(plans: plans, presetName: preset.name)
        }
    }

    /// Track des aktuell laufenden Preset-Namens für die Session-
    /// Persistenz (ersetzt den hardgecoded "quickClean"-String).
    private var runningPresetName: String = ""

    /// Startet eine einphasige Reinigung (Timer-only). Overlay-Mode
    /// entsprechend dem Kind der Phase: Display-Kind → pureBlack + Gamma-
    /// Dim, sonst Liquid Glass.
    private func startQuickClean(plan: PhasePlan, presetName: String) {
        WipelyLogger.ui.info(
            "QuickClean starten (\(presetName, privacy: .public), \(Int(plan.duration), privacy: .public)s)"
        )

        HapticsPlayer.shared.play(.start)
        canStart = false
        currentMode = .quickClean
        runningPresetName = presetName
        overlayMode = plan.kind.isDisplayPhase ? .pureBlack : .liquidGlass

        enterFullscreen()
        sleepInhibitor.start(reason: "Wipely: \(presetName) läuft")
        if plan.kind.isDisplayPhase {
            displayDimmer.dim(to: 0.12)
        }

        quickCleanViewModel.start(
            duration: plan.duration,
            onFinished: { [weak self] in
                self?.cleanupAfterCleaning()
            }
        )

        do {
            try inputBlocker.start()
        } catch {
            WipelyLogger.ui.error(
                "InputBlocker konnte nicht gestartet werden: \(String(describing: error), privacy: .public)"
            )
            quickCleanViewModel.stop()
            sleepInhibitor.stop()
            exitFullscreen()
            currentMode = .none
            canStart = true
            return
        }

        startPowerSourceCycleListener()
    }

    /// Startet eine mehrphasige Reinigung mit der übergebenen Phasen-Liste.
    /// Overlay-Mode + Gamma-Dim wechseln automatisch je Phasen-Kind.
    private func startFullClean(plans: [PhasePlan], presetName: String) {
        let total = plans.reduce(0) { $0 + $1.duration }
        WipelyLogger.ui.info(
            "FullClean starten (\(presetName, privacy: .public), \(Int(total), privacy: .public)s total, \(plans.count, privacy: .public) Phasen)"
        )

        HapticsPlayer.shared.play(.start)
        canStart = false
        currentMode = .fullClean
        runningPresetName = presetName
        overlayMode = plans[0].kind.isDisplayPhase ? .pureBlack : .liquidGlass

        enterFullscreen()
        sleepInhibitor.start(reason: "Wipely: \(presetName) läuft")

        fullCleanViewModel.start(
            plans: plans,
            onPhaseChange: { [weak self] phase in
                guard let self else { return }
                // Phase-Wechsel mit Haptik bestätigen (außer der ersten,
                // die wurde schon mit `.start` getrackt — onPhaseChange
                // feuert auch beim ersten Start).
                if self.fullCleanViewModel.currentPhaseIndex > 0 {
                    HapticsPlayer.shared.play(.phaseChange)
                }
                // Display-Phase triggert Pure-Black-Overlay + Software-
                // Gamma-Dim (M3.7). Nicht-Display-Phasen lösen das Dim
                // wieder auf, falls eine Vor-Phase es gesetzt hatte.
                self.overlayMode = phase.isDisplayPhase ? .pureBlack : .liquidGlass
                if phase.isDisplayPhase {
                    self.displayDimmer.dim(to: 0.12)
                } else {
                    self.displayDimmer.restore()
                }
            },
            onFinished: { [weak self] in
                self?.cleanupAfterCleaning()
            }
        )

        do {
            try inputBlocker.start()
        } catch {
            WipelyLogger.ui.error(
                "InputBlocker konnte nicht gestartet werden: \(String(describing: error), privacy: .public)"
            )
            fullCleanViewModel.stop()
            sleepInhibitor.stop()
            exitFullscreen()
            currentMode = .none
            canStart = true
            return
        }

        startPowerSourceCycleListener()
    }

    /// Bricht eine laufende Reinigung sofort ab. Wird vom Ladekabel-Zyklus
    /// und zukünftig anderen Unlock-Pfaden aufgerufen.
    func abortCleaning() {
        guard isCleaningActive else { return }
        WipelyLogger.ui.info("Reinigung manuell abgebrochen")

        switch currentMode {
        case .quickClean:
            quickCleanViewModel.stop()
        case .fullClean:
            fullCleanViewModel.stop()
        case .infinite:
            infiniteCleanViewModel.stop()
        case .none:
            break
        }

        cleanupAfterCleaning()
    }

    /// Startet den Unendlichkeits-Modus. Wichtig: Der Ladekabel-Zyklus wird
    /// hier zwangsweise aktiviert (unabhängig von `settings.chargerCycleEnabled`),
    /// weil er die einzige User-seitige Unlock-Methode in diesem Modus ist.
    /// Der Confirm-Dialog vor dem Aufruf klärt das mit dem User.
    func startInfiniteClean() {
        guard canStart else { return }

        WipelyLogger.ui.info("InfiniteClean starten")
        HapticsPlayer.shared.play(.start)
        canStart = false
        currentMode = .infinite
        runningPresetName = "infinite"
        overlayMode = .liquidGlass  // Material-Hintergrund, kein Pure-Black

        enterFullscreen()
        sleepInhibitor.start(reason: "Wipely: Unendlichkeits-Modus")

        infiniteCleanViewModel.start()

        do {
            try inputBlocker.start()
        } catch {
            WipelyLogger.ui.error(
                "InfiniteClean: InputBlocker-Start fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
            infiniteCleanViewModel.stop()
            sleepInhibitor.stop()
            exitFullscreen()
            currentMode = .none
            canStart = true
            return
        }

        // Ladekabel-Zyklus-Monitor IMMER starten — egal was Settings sagen.
        startPowerSourceCycleListener(overrideSettings: true)
    }


    // MARK: - Private Helpers

    /// Räumt alle aktiven Systeme auf, speichert eine Session ins SwiftData-
    /// Log, verlässt den Fullscreen-Mode, und setzt ViewModel zurück. Wird sowohl vom Timer-
    /// Ende als auch von abortCleaning() aufgerufen. Der Overlay
    /// verschwindet automatisch, weil isCleaningActive auf
    /// quickCleanViewModel.state hängt.
    private func cleanupAfterCleaning() {
        // PowerSource-Monitor stoppen, damit nachfolgende Kabel-Wackler
        // keine falschen abortCleaning-Aufrufe auslösen.
        powerSourceMonitor.stopMonitoring()

        // Bewertung, BEVOR wir reset()en: Timer natürlich durchgelaufen?
        // Wird sowohl für die Session-Persistenz als auch für den
        // Abschluss-Moment gebraucht.
        let didCompleteSuccessfully = wasCurrentCleaningSuccessful()

        // Session persistieren, BEVOR wir reset()en (sonst sind die Daten weg).
        persistSessionIfPossible(completed: didCompleteSuccessfully)

        inputBlocker.stop()
        sleepInhibitor.stop()
        displayDimmer.restore()  // Safety-Net: falls Display-Phase aktiv war
        quickCleanViewModel.reset()
        fullCleanViewModel.reset()
        infiniteCleanViewModel.reset()
        exitFullscreen()
        overlayMode = .liquidGlass  // zurück auf Default für nächsten Start
        currentMode = .none
        canStart = true

        // Abschluss-Moment erst JETZT triggern — nach Fullscreen-Exit, damit
        // das Glas-Panel im normalen Hauptfenster sichtbar ist, nicht im
        // verschwindenden Overlay. Nur bei natürlichem Timer-End zeigen,
        // nicht bei Abbruch via Ladekabel — ein Abbruch ist kein
        // „abgeschlossenes Ritual".
        if didCompleteSuccessfully {
            HapticsPlayer.shared.play(.completion)
            let count = currentSessionCount()
            completionMomentViewModel.show(sessionNumber: count)
            // Nach dem Abschluss-Moment: prüfen, ob neue Badges dazukamen.
            // Ein kleiner Delay, damit der CompletionMoment seine 2.5 s
            // Bühnenzeit ungestört bekommt — das Toast erscheint danach.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.7) { [weak self] in
                self?.detectAndAnnounceNewBadges()
            }
        } else {
            // Abbruch: spürbarer Level-Change, damit der User weiß
            // „die Reinigung ist unterbrochen, nicht einfach vorbei".
            HapticsPlayer.shared.play(.abort)
        }
    }


    /// Nach jeder erfolgreichen Reinigung: Sessions neu fetchen, Badges
    /// auswerten, mit dem persistierten Stand vergleichen und neu
    /// erreichte Badges sowohl in `AppSettings.unlockedBadges` mit Datum
    /// stempeln als auch via `badgeNotifier` als Toast triggern.
    private func detectAndAnnounceNewBadges() {
        guard let sessionStore, let settings else { return }

        do {
            let sessions = try sessionStore.fetchAll()

            // Streak frisch berechnen, damit Streak-basierte Badges
            // (weekStreak, monthStreak) korrekt erkannt werden.
            let streak = StreakCalculator.compute(
                from: sessions,
                previouslyFrozen: settings.streakFrozenDays,
                freezesAvailable: settings.streakFreezesAvailable
            )
            let longestEver = max(streak.longest, settings.longestStreakEver)

            let unlocked = BadgeEvaluator.evaluate(
                sessions: sessions,
                longestStreak: longestEver
            )

            // Vergleich mit Persistenz: was ist neu?
            var stamps = settings.unlockedBadges
            var newlyUnlocked: [Badge] = []
            for badge in unlocked where stamps[badge.rawValue] == nil {
                stamps[badge.rawValue] = Date()
                newlyUnlocked.append(badge)
            }

            if !newlyUnlocked.isEmpty {
                settings.unlockedBadges = stamps
                badgeNotifier?.enqueue(newlyUnlocked)
                WipelyLogger.app.info(
                    "Neue Badges live freigeschaltet: \(newlyUnlocked.map(\.rawValue).joined(separator: ", "), privacy: .public)"
                )
            }
        } catch {
            WipelyLogger.app.error(
                "Badge-Auswertung nach Reinigung fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
        }
    }

    /// Bewertet, ob die aktuelle Reinigung natürlich (Timer durch) oder
    /// vorzeitig (Ladekabel / manuell) beendet wurde.
    private func wasCurrentCleaningSuccessful() -> Bool {
        switch currentMode {
        case .quickClean:
            return quickCleanViewModel.remaining <= 0
        case .fullClean:
            // Natürliches Ende: State finished + in letzter Phase angekommen
            // + deren Timer abgelaufen. Das funktioniert für beliebig viele
            // Phasen, nicht mehr an Display-Phase gebunden.
            return fullCleanViewModel.state == .finished
                && fullCleanViewModel.currentPhaseIndex == fullCleanViewModel.totalPhaseCount - 1
                && fullCleanViewModel.phaseRemaining <= 0
                && fullCleanViewModel.totalPhaseCount > 0
        case .infinite:
            // Unendlichkeits-Modus kennt kein natürliches Ende — jeder
            // Abschluss ist per Definition ein User-triggerte Abbruch.
            // Trotzdem einen Abschluss-Moment zeigen, damit der User ein
            // freundliches Feedback bekommt.
            return true
        case .none:
            return false
        }
    }

    /// Liest die aktuelle Gesamt-Session-Zahl aus dem Store. Silent-fail
    /// auf 0 bei fehlendem Store oder Fetch-Fehler — der Abschluss-Moment
    /// darf nicht crashen, nur weil SwiftData mal kurz zickt.
    private func currentSessionCount() -> Int {
        guard let sessionStore else { return 0 }
        do {
            return try sessionStore.fetchAll().count
        } catch {
            WipelyLogger.persistence.error(
                "Session-Count-Query fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
            return 0
        }
    }


    // MARK: - Fullscreen-Handling

    /// Schaltet das MainWindow in den echten macOS-Fullscreen-Mode.
    /// Menüleiste + Dock werden ausgeblendet, saubere Ritual-Atmosphäre.
    private func enterFullscreen() {
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow else {
            WipelyLogger.ui.notice("enterFullscreen: keyWindow nicht gefunden")
            return
        }
        if !window.styleMask.contains(.fullScreen) {
            window.toggleFullScreen(nil)
        }
    }

    /// Verlässt den Fullscreen-Mode wieder.
    private func exitFullscreen() {
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow else {
            WipelyLogger.ui.notice("exitFullscreen: keyWindow nicht gefunden")
            return
        }
        if window.styleMask.contains(.fullScreen) {
            window.toggleFullScreen(nil)
        }
    }

    /// Baut aus dem aktuellen Cleaning-Modus eine CleaningSession und
    /// speichert sie im SessionStore. Silent fail, falls kein Store
    /// konfiguriert ist (Tests) oder Save fehlschlägt.
    private func persistSessionIfPossible(completed: Bool) {
        guard let sessionStore else {
            WipelyLogger.persistence.notice("Kein SessionStore konfiguriert — Session wird nicht persistiert")
            return
        }

        let startedAt: Date?
        let elapsed: TimeInterval
        // presetName: seit M5-Preset-Editor der freie User-Name. Fallback
        // auf die alten Built-In-Identifier, falls runningPresetName mal
        // leer sein sollte (sollte nicht passieren, aber defensive wins).
        let presetName: String = runningPresetName.isEmpty
            ? (currentMode == .fullClean ? "fullClean" : "quickClean")
            : runningPresetName

        switch currentMode {
        case .quickClean:
            startedAt = quickCleanViewModel.startedAt
            elapsed = quickCleanViewModel.totalDuration - quickCleanViewModel.remaining
        case .fullClean:
            startedAt = fullCleanViewModel.startedAt
            if let started = fullCleanViewModel.startedAt {
                elapsed = Date().timeIntervalSince(started)
            } else {
                elapsed = 0
            }
        case .infinite:
            startedAt = infiniteCleanViewModel.startedAt
            elapsed = infiniteCleanViewModel.elapsed
        case .none:
            WipelyLogger.persistence.notice("Keine Cleaning-Modus aktiv — nichts zu speichern")
            return
        }

        guard let startedAt else {
            WipelyLogger.persistence.error("Kein startedAt-Timestamp — Session kann nicht persistiert werden")
            return
        }

        let session = CleaningSession(
            startedAt: startedAt,
            duration: elapsed,
            preset: presetName,
            completed: completed
        )

        do {
            try sessionStore.save(session)
        } catch {
            WipelyLogger.persistence.error(
                "Session-Save fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
        }
    }

    /// Startet den Ladekabel-Zyklus-Listener. Bei einem kompletten
    /// Unplug-Plug-Zyklus innerhalb von 5 Sekunden wird die Reinigung
    /// vorzeitig beendet.
    ///
    /// - Parameter overrideSettings: Wenn `true`, wird der Monitor auch
    ///   dann gestartet, wenn `settings.chargerCycleEnabled == false`.
    ///   Für den Unendlichkeits-Modus essenziell — dort ist das Ladekabel
    ///   die einzige verlässliche Unlock-Methode.
    private func startPowerSourceCycleListener(overrideSettings: Bool = false) {
        if !overrideSettings {
            guard settings?.chargerCycleEnabled ?? true else {
                WipelyLogger.power.info("Ladekabel-Zyklus per Einstellung deaktiviert")
                return
            }
        }
        powerSourceMonitor.startMonitoring(onCycle: { [weak self] in
            guard let self else { return }
            guard self.isCleaningActive else { return }
            WipelyLogger.power.info("Ladekabel-Zyklus — Reinigung wird beendet")
            self.abortCleaning()
        })
    }



    // MARK: - Debug-Tooling (#if DEBUG)

    #if DEBUG
    /// Debug-Mini-Reinigung: wie startCleaning, aber 5 Sek statt 60.
    /// Spart das 60-Sekunden-Warten bei Iteration.
    func runDebugBlockTest() {
        guard canStart else { return }

        WipelyLogger.ui.info("Debug-Mini-Reinigung (5s)")
        canStart = false
        currentMode = .quickClean
        runningPresetName = "debug-mini"
        overlayMode = .liquidGlass

        enterFullscreen()
        sleepInhibitor.start(reason: "Wipely: Debug-Reinigung läuft")

        quickCleanViewModel.start(
            duration: 5,
            onFinished: { [weak self] in
                self?.cleanupAfterCleaning()
            }
        )

        do {
            try inputBlocker.start()
        } catch {
            WipelyLogger.input.error(
                "Debug-Mini-Reinigung: Blocker-Start fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
            quickCleanViewModel.stop()
            sleepInhibitor.stop()
            exitFullscreen()
            currentMode = .none
            canStart = true
            return
        }

        startPowerSourceCycleListener()
    }

    /// Debug-Display-Phase: zeigt den Pure-Black-Overlay für 10 Sekunden
    /// mit Countdown in der Ecke + pulsierendem Mint-Punkt. Test-Isolat
    /// für M2.1 (vor der Integration in FullClean in M2.2).
    func runDebugDisplayPhaseTest() {
        guard canStart else { return }

        WipelyLogger.ui.info("Debug-Display-Phase (10s)")
        canStart = false
        currentMode = .quickClean  // nutzt intern QuickCleanViewModel
        runningPresetName = "debug-display"
        overlayMode = .pureBlack

        enterFullscreen()
        sleepInhibitor.start(reason: "Wipely: Debug-Display-Phase")
        displayDimmer.dim(to: 0.12)  // M3.7 Software-Dim für Display-Phase

        quickCleanViewModel.start(
            duration: 10,
            onFinished: { [weak self] in
                self?.cleanupAfterCleaning()
            }
        )

        do {
            try inputBlocker.start()
        } catch {
            WipelyLogger.input.error(
                "Debug-Display-Phase: Blocker-Start fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
            quickCleanViewModel.stop()
            sleepInhibitor.stop()
            exitFullscreen()
            currentMode = .none
            canStart = true
            return
        }

        startPowerSourceCycleListener()
    }

    /// Debug-Rundum-Pflege: Speed-Variante mit 5 Sek pro Phase (15s total)
    /// statt der echten 60/45/75 = 180s. Testet den kompletten FullClean-
    /// Flow inkl. Phasen-Übergänge und Overlay-Mode-Switch.
    func runDebugFullCleanTest() {
        guard canStart else { return }

        WipelyLogger.ui.info("Debug-FullClean (5s pro Phase)")
        canStart = false
        currentMode = .fullClean
        runningPresetName = "debug-fullclean"
        overlayMode = .liquidGlass

        enterFullscreen()
        sleepInhibitor.start(reason: "Wipely: Debug-FullClean")

        fullCleanViewModel.startWithDefaultPhases(
            phaseDurationProvider: { _ in 5 },  // jede Phase nur 5s
            onPhaseChange: { [weak self] phase in
                guard let self else { return }
                self.overlayMode = phase.isDisplayPhase ? .pureBlack : .liquidGlass
                if phase.isDisplayPhase {
                    self.displayDimmer.dim(to: 0.12)
                } else {
                    self.displayDimmer.restore()
                }
            },
            onFinished: { [weak self] in
                self?.cleanupAfterCleaning()
            }
        )

        do {
            try inputBlocker.start()
        } catch {
            WipelyLogger.input.error(
                "Debug-FullClean: Blocker-Start fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
            fullCleanViewModel.stop()
            sleepInhibitor.stop()
            exitFullscreen()
            currentMode = .none
            canStart = true
            return
        }

        startPowerSourceCycleListener()
    }
    #endif
}
