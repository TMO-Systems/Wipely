//
//  WipelyUpdater.swift
//  Wipely › Core › Updater
//
//  Sparkle-basierter Auto-Updater für den Direct-Download-Pfad
//  (Release-Build). Wipely wird außerhalb des Mac App Store verteilt; damit Nutzer:
//  innen trotzdem eine saubere Update-Erfahrung bekommen („Neue Version
//  verfügbar — jetzt installieren?"), nutzen wir Sparkle — den De-facto-
//  Standard für macOS-Apps seit 2006, ~10 000+ Apps (Transmission, Bear,
//  Rectangle, 1Password u. v. a.).
//
//  WIE DER UPDATE-FLOW LÄUFT
//  1. Beim App-Start (und dann alle 24 h) lädt Sparkle stillschweigend
//     das Appcast-XML von tmo-systems.de/apps/wipely/appcast.xml.
//  2. Das XML listet die aktuelle Version, Release-Notes und DMG-URL.
//  3. Wenn neuer als die installierte: Sparkle zeigt einen freundlichen
//     Dialog mit Release-Notes und einem „Installieren"-Button.
//  4. User klickt → DMG wird verifiziert (EdDSA-Signatur) → installiert
//     → App startet mit neuer Version neu.
//
//  WARUM EdDSA-SIGNATUR
//  Ohne Signatur-Prüfung könnte jemand in einem offenen WLAN den
//  Appcast-Feed abfangen und eine Malware-Version unterjubeln. Sparkle
//  prüft EdDSA-Signaturen über das DMG; der `SUPublicEDKey` in der
//  Info.plist ist unser öffentlicher Anteil des Key-Paares. Der private
//  Key bleibt sicher im macOS-Schlüsselbund auf dem Build-Rechner.
//
//  DEBUG-VERHALTEN
//  Ohne gesetzte `SUFeedURL` (nicht in Debug-Configs gesetzt) loggt
//  Sparkle einmal „no feed URL, skipping" und tut nichts. Kein Fehler,
//  keine UI-Störung im Debug. Im Release-Build wird die URL via
//  `plutil`-Patch in `scripts/release.sh` nach dem Archive-Export gesetzt.
//

import SwiftUI
import Combine
import Sparkle


extension Notification.Name {
    /// Wird gepostet, wenn der User in den Einstellungen den
    /// `autoUpdateCheckEnabled`-Toggle umschaltet. WipelyUpdater
    /// reagiert darauf und synchronisiert Sparkle's
    /// `automaticallyChecksForUpdates`-Flag.
    static let wipelyAutoUpdatePreferenceChanged = Notification.Name("de.jeskekox.Wipely.autoUpdatePreferenceChanged")
}


/// Hält `SPUStandardUpdaterController` für die gesamte App-Lifetime.
/// `@MainActor`, weil Sparkle's UI-Aufrufe (Update-Sheets) Main-Thread
/// erwarten.
@MainActor
final class WipelyUpdater {

    /// Der Controller, der Sparkle's Updater + User-Driver kapselt.
    /// `startingUpdater: true` startet den Hintergrund-Check sofort nach
    /// Init-Abschluss. `updaterDelegate`/`userDriverDelegate` = nil
    /// heißt: wir nutzen Sparkle's Default-UX (Standard-Update-Sheet mit
    /// Release-Notes-Anzeige und Install-/Später-Button). Wenn wir
    /// später eine App-eigene Update-UI wollen, können wir einen eigenen
    /// Delegate einhängen.
    let controller: SPUStandardUpdaterController

    init() {
        self.controller = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
        // Enterprise-Audit D3: GDPR-konformes Opt-Out für automatische
        // Update-Checks. Jeder Update-Check ist ein HTTP-Call mit IP +
        // User-Agent — also Datenverarbeitung im Sinne der DSGVO. Wir
        // lesen die User-Präferenz aus UserDefaults und überschreiben
        // Sparkle's Default. Settings-UI bietet einen Toggle.
        applyUserAutoCheckPreference()

        // F-14: SettingsView postet bei Toggle-Wechsel eine Notification,
        // damit Sparkle live reagiert statt App-Restart abzuwarten.
        NotificationCenter.default.addObserver(
            forName: .wipelyAutoUpdatePreferenceChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // queue: .main → Closure läuft garantiert auf dem Main-Thread,
            // der Compiler weiß das aber nicht (Closure ist nonisolated).
            MainActor.assumeIsolated { self?.applyUserAutoCheckPreference() }
        }
    }

    /// Kurzhand-Zugriff auf den Updater, den wir an das
    /// „Nach Updates suchen…"-Menu-Item weiterreichen.
    var updater: SPUUpdater { controller.updater }


    /// Synchronisiert Sparkle's `automaticallyChecksForUpdates`-Flag mit
    /// der User-Präferenz in UserDefaults. Wird beim Init aufgerufen und
    /// kann von der Settings-UI bei Toggle-Wechsel neu aufgerufen werden.
    func applyUserAutoCheckPreference() {
        let key = "de.jeskekox.Wipely.settings.autoUpdateCheckEnabled"
        // Default: an (Sicherheits-Updates wichtig). User kann deaktivieren.
        let enabled: Bool
        if UserDefaults.standard.object(forKey: key) == nil {
            enabled = true
        } else {
            enabled = UserDefaults.standard.bool(forKey: key)
        }
        controller.updater.automaticallyChecksForUpdates = enabled
    }
}


/// Adapter zwischen Sparkle's KVO-basiertem `canCheckForUpdates` und
/// SwiftUI's `@Published`. Damit kann der Menu-Button automatisch grau
/// werden, während ein Check/Install schon läuft.
///
/// `ObservableObject` statt `@Observable`, weil Sparkle's Publisher-API
/// auf das ältere Combine-Protokoll zugeschnitten ist. Funktioniert mit
/// SwiftUI genauso.
@MainActor
final class CheckForUpdatesViewModel: ObservableObject {

    @Published var canCheckForUpdates: Bool = false

    init(updater: SPUUpdater) {
        // `publisher(for: \.canCheckForUpdates)` stellt einen Combine-
        // Publisher auf die KVO-Property bereit. `assign(to:)` bindet
        // direkt an unsere `@Published`-Property, fertig. Keine manuelle
        // Subscription-Verwaltung nötig.
        updater.publisher(for: \.canCheckForUpdates)
            .assign(to: &$canCheckForUpdates)
    }
}


/// SwiftUI-View für den Menüpunkt „Nach Updates suchen…". Wird im
/// Wipely-Menü per `CommandGroup` platziert. `@StateObject` sorgt
/// dafür, dass der ViewModel die View-Lifetime überlebt (menu items
/// werden von SwiftUI manchmal neu evaluiert — würde mit `@ObservedObject`
/// zu Resource-Leaks führen).
struct CheckForUpdatesView: View {

    @StateObject private var viewModel: CheckForUpdatesViewModel
    private let updater: SPUUpdater

    init(updater: SPUUpdater) {
        self._viewModel = StateObject(wrappedValue: CheckForUpdatesViewModel(updater: updater))
        self.updater = updater
    }

    var body: some View {
        Button("Nach Updates suchen…") {
            updater.checkForUpdates()
        }
        .disabled(!viewModel.canCheckForUpdates)
    }
}
