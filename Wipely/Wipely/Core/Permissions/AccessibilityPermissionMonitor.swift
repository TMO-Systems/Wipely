//
//  AccessibilityPermissionMonitor.swift
//  Wipely › Core › Permissions
//
//  Observer-Klasse, die den Accessibility-Permission-Status regelmäßig
//  pollt und UI-Observer automatisch benachrichtigt.
//
//  WARUM POLLING (statt Event-Callback)?
//  macOS bietet KEINEN nativen Callback für Accessibility-State-Changes.
//  Der einzige zuverlässige Weg: in kurzen Abständen frisch abfragen.
//  0.5s sind schnell genug, dass sich Auto-Advance im Onboarding wie
//  „automatisch" anfühlt, aber langsam genug, dass die CPU nicht leidet
//  (macht effektiv 2 Syscalls pro Sekunde).
//
//  @OBSERVABLE — SWIFT'S MODERNER STATE-REACTIVITY-MECHANISMUS
//  Seit macOS 14 / Swift 5.9. Alle stored properties einer @Observable-
//  Klasse sind automatisch beobachtbar: SwiftUI-Views, die die Property
//  lesen, werden bei jeder Änderung neu gerendert. Ersetzt das alte
//  `ObservableObject` + `@Published` - Pattern.
//
//  Analogie: wie Vue's `ref()`/`reactive()` oder MobX-Observables.
//  Die Magie: der Macro generiert unter der Haube Getter/Setter, die
//  SwiftUI's Dependency-Tracking triggern.
//
//  LIFECYCLE
//  - init: startet den Polling-Task automatisch (falls autoStart=true)
//  - deinit: Task wird automatisch gecancelt
//  - @MainActor garantiert, dass State-Änderungen auf dem UI-Thread passieren
//

import Foundation
// `os` für Logger.info() — muss in jeder Datei importiert werden, die einen
// Logger aus WipelyLogger benutzt.
import os


@MainActor
@Observable
final class AccessibilityPermissionMonitor {

    // MARK: Observable State

    /// Aktueller Permission-Status. UI beobachtet diese Property und
    /// rendert bei Änderung automatisch neu.
    /// `private(set)` = extern nur lesbar, intern schreibbar. Analogie:
    /// PHP `public readonly` — Getter ohne Setter für Aufrufer.
    private(set) var isGranted: Bool = false


    // MARK: Dependencies

    /// Abstraktion der Permission-Quelle. In Produktion: echte AX-API,
    /// in Tests: Mock.
    private let provider: AccessibilityPermissionProviding

    /// Intervall zwischen Polling-Checks. Default 500ms.
    /// Als `Duration` (Swift 5.7+, modern time API).
    private let pollingInterval: Duration

    /// Referenz auf den laufenden Polling-Task, damit wir ihn cancel können.
    private var pollingTask: Task<Void, Never>?

    /// Flag: wurde der macOS-System-Prompt in dieser App-Session schon ausgelöst?
    /// Wichtig, weil der Aufruf bei Ablehnung rate-limited wird — wir wollen
    /// ihn pro Session nur einmal triggern.
    private var hasTriggeredSystemPrompt: Bool = false


    // MARK: Init / Deinit

    /// - Parameters:
    ///   - provider: Quelle der Permission-Info. `nil` (Default) = echte AX-API.
    ///   - pollingInterval: Abstand zwischen Checks (Default: 500ms).
    ///   - autoStart: Wenn true, startet Polling sofort. Tests setzen false.
    ///
    /// Swift-6-Concurrency-Detail: `provider` hat `nil` als Default statt
    /// `SystemAccessibilityPermission()`, weil Default-Parameter-Expressions
    /// in einem anderen Isolations-Kontext evaluiert werden und eine Instanz-
    /// erzeugung dort unter Strict Concurrency problematisch ist. Wir
    /// erzeugen die Default-Instanz im init-Body, der @MainActor-isoliert ist.
    init(
        provider: AccessibilityPermissionProviding? = nil,
        pollingInterval: Duration = .milliseconds(500),
        autoStart: Bool = true
    ) {
        self.provider = provider ?? SystemAccessibilityPermission()
        self.pollingInterval = pollingInterval

        // Initialen Status sofort lesen — noch bevor Polling startet,
        // damit UI direkt einen korrekten Wert sieht.
        self.isGranted = self.provider.isGranted()

        if autoStart {
            startPolling()
        }
    }

    // Kein deinit: Der Polling-Task nutzt `[weak self]`. Sobald der Monitor
    // freigegeben wird, kommt im nächsten Polling-Tick `guard let self else`
    // null und der Task terminiert sich selbst. Das Fehlen eines explizit
    // geschriebenen deinit verhindert den Swift-6-Concurrency-Konflikt
    // (MainActor-Property aus nicht-isolated deinit lesen).


    // MARK: Public API

    /// Startet den Polling-Task. Idempotent — mehrfacher Aufruf hat keinen
    /// Effekt (verhindert doppelte Tasks).
    func startPolling() {
        guard pollingTask == nil else { return }

        pollingTask = Task { [weak self] in
            // `[weak self]` verhindert einen Retain-Cycle: wenn der Monitor
            // freigegeben wird, kann der Task weiterlaufen, ohne ihn am
            // Leben zu halten. `guard let self` entpackt jede Iteration
            // neu — wenn self weg ist, bricht die Schleife ab.
            while !Task.isCancelled {
                guard let self else { return }

                // Aktuellen Status frisch lesen.
                let current = self.provider.isGranted()

                // Nur publizieren, wenn sich etwas geändert hat — spart
                // unnötige UI-Renders.
                if current != self.isGranted {
                    self.isGranted = current
                    WipelyLogger.auth.info(
                        "Accessibility-Permission state changed: \(current ? "granted" : "revoked", privacy: .public)"
                    )
                }

                // Warten bis zum nächsten Tick.
                // `try?` weil Task.sleep bei Cancel throws — dann brechen
                // wir die Schleife über `Task.isCancelled` ab, nicht über
                // den Throw. Kein Rethrow nötig.
                try? await Task.sleep(for: self.pollingInterval)
            }
        }
    }

    /// Stoppt das Polling. Nützlich für Tests oder manuelles Lifecycle-Management.
    func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    /// Delegiert die Permission-Anfrage an den Provider (z.B. für Button-Tap).
    func requestAccess() {
        provider.requestAccess()
    }

    /// Triggered den macOS-System-Prompt „App will Bedienungshilfen nutzen"
    /// EINMAL pro Session. Zweck: Wipely wird dadurch proaktiv in der
    /// Systemeinstellungs-Liste registriert, sodass der User es dort nur
    /// noch abhaken muss — kein manuelles Hinzufügen per „+"-Button nötig.
    ///
    /// Idempotent: mehrfacher Aufruf macht nach dem ersten Mal nichts mehr.
    /// Wird außerdem übersprungen, wenn die Permission schon erteilt ist.
    func registerWithSystemIfNeeded() {
        guard !isGranted else { return }
        guard !hasTriggeredSystemPrompt else { return }
        hasTriggeredSystemPrompt = true
        WipelyLogger.auth.info("Triggering system accessibility prompt to register app")
        provider.requestAccess()
    }

    /// Delegiert den Systemeinstellungs-Öffnen an den Provider.
    func openSystemSettings() {
        provider.openSystemSettings()
    }

    /// Delegiert das Anzeigen der Wipely.app im Finder an den Provider.
    /// Nötig, weil macOS unsere App (sandboxed) nicht automatisch in die
    /// Bedienungshilfen-Liste einträgt — User muss sie per „+" hinzufügen.
    func revealAppInFinder() {
        provider.revealAppInFinder()
    }

    /// Komfort-Methode: öffnet Systemeinstellungen UND Finder gleichzeitig.
    /// Der optimale Ein-Klick-Weg für den User, um beide Fenster neben-
    /// einander zu haben und Wipely aus dem Finder per Drag-&-Drop in
    /// die Bedienungshilfen-Liste zu ziehen.
    func openSettingsAndRevealApp() {
        provider.openSystemSettings()
        provider.revealAppInFinder()
    }
}
