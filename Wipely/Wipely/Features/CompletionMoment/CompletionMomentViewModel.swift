//
//  CompletionMomentViewModel.swift
//  Wipely › Features › CompletionMoment
//
//  Der kleine Glas-Moment am Ende einer Reinigung. Zeigt für wenige Sekunden
//  „Gereinigt. Session N." und blendet sich dann automatisch wieder aus.
//
//  WARUM EIN EIGENER VIEWMODEL
//  Wir könnten den State auch direkt im MainWindowViewModel halten, aber der
//  hat schon viel zu tun (Cleaning-Orchestrierung, Fullscreen, SessionStore,
//  Power-Listener). Der Abschluss-Moment ist ein eigenes kleines Kapitel
//  mit eigenem Timer und klarem Lebenszyklus — separater ViewModel hält die
//  Verantwortungen getrennt und macht's testbar.
//
//  LEBENSZYKLUS
//    show(sessionNumber:) → isVisible=true, startet Auto-Dismiss-Timer
//    ... 2.5s ...        → isVisible=false, Timer räumt sich selbst auf
//    dismiss()           → manueller Abbruch, Timer wird cancelled
//
//  Mehrfach-Show ohne Dismiss überschreibt die laufende Anzeige mit neuer
//  Session-Nummer und resettet den Timer (sinnvoll für schnelles
//  Start-Stopp-Start während der Entwicklung).
//

import Foundation
import os


@MainActor
@Observable
final class CompletionMomentViewModel {

    // MARK: Observable State

    /// Ob das Glas-Panel aktuell angezeigt werden soll.
    private(set) var isVisible: Bool = false

    /// Nummer der gerade abgeschlossenen Session (1-basiert). Nur
    /// gültig, solange `isVisible == true`.
    private(set) var sessionNumber: Int = 0


    // MARK: Konfiguration

    /// Anzeigedauer in Sekunden. 2.5s ist der Kompromiss zwischen „kurz
    /// genug, um nicht zu nerven" und „lang genug, damit VoiceOver-User
    /// den Announcement noch hören". 2-3s war die Milestone-Spanne.
    private let displayDuration: TimeInterval

    /// Aktuell laufender Auto-Dismiss-Timer. `Timer` statt `Task` bewusst,
    /// weil wir in QuickCleanViewModel schon schlechte Erfahrung mit
    /// Task-basierten Timern und EXC_BAD_ACCESS in objc_release hatten —
    /// scheduledTimer ist stabiler und auf MainActor einfach verdrahtbar.
    private var dismissTimer: Timer?


    // MARK: Init

    init(displayDuration: TimeInterval = 2.5) {
        self.displayDuration = displayDuration
    }


    // MARK: Public API

    /// Zeigt den Abschluss-Moment für die übergebene Session-Nummer und
    /// blendet ihn nach `displayDuration` Sekunden wieder aus. Bei einem
    /// zweiten Aufruf, solange der erste noch läuft, wird die Anzeige mit
    /// der neuen Nummer überschrieben und der Timer frisch gestartet.
    func show(sessionNumber: Int) {
        WipelyLogger.ui.info("Abschluss-Moment für Session \(sessionNumber, privacy: .public)")

        self.sessionNumber = sessionNumber
        self.isVisible = true

        dismissTimer?.invalidate()
        dismissTimer = Timer.scheduledTimer(withTimeInterval: displayDuration, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.dismiss()
            }
        }
    }

    /// Sofortiges Ausblenden. Wird vom Auto-Dismiss-Timer aufgerufen und
    /// kann auch manuell aufgerufen werden (z.B. wenn der User sofort eine
    /// neue Reinigung startet).
    func dismiss() {
        dismissTimer?.invalidate()
        dismissTimer = nil
        isVisible = false
    }
}
