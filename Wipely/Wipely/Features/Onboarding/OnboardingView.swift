//
//  OnboardingView.swift
//  Wipely › Features › Onboarding
//
//  Einmaliger Willkommens-Wizard für neue Nutzer. Sechs Steps, linear:
//
//    1. Willkommen       — Vision der App
//    2. Sprache          — Lokalisierung (Default: System)
//    3. Erscheinungsbild — Hell/Dunkel/System + Farbschema (Theme)
//    4. Berechtigung     — Accessibility-Permission anfordern (blockierend)
//    5. Autostart        — Opt-in für Login-Item
//    6. Bereit           — Fertig-Button schließt den Wizard
//
//  ROUTING
//  RootView zeigt diesen View, solange AppSettings.hasCompletedOnboarding
//  false ist. Step 2 delegiert an die vorhandene Permission-Logik aus
//  AccessibilityPermissionMonitor — kein Reimplementieren nötig. Step 3
//  toggelt AppSettings.autostartEnabled direkt (das triggert via didSet
//  schon den echten SMAppService-Aufruf).
//
//  DESIGN
//  Single-Window-Wizard: Header mit Schritt-Indikator oben, Content in der
//  Mitte, Navigation (Zurück/Weiter) unten. Bewusst keine Sidebar, bewusst
//  keine Animationen — Onboarding darf ruhig und klar wirken.
//

import SwiftUI
import os


struct OnboardingView: View {

    @Environment(AppSettings.self) private var settings
    @Environment(AccessibilityPermissionMonitor.self) private var monitor

    @State private var viewModel = OnboardingViewModel()

    var body: some View {
        VStack(spacing: 0) {

            // MARK: Schritt-Indikator (oben)
            StepIndicator(currentStep: viewModel.currentStep)
                .padding(.top, WipelySpacing.l)
                .padding(.horizontal, WipelySpacing.xl)

            // MARK: Content (Mitte)
            // Scrollt nur, wenn ein Schritt höher ist als das Fenster.
            // Schritt-Indikator und Navigation bleiben dadurch immer sichtbar.
            GeometryReader { proxy in
                ScrollView {
                    stepContent
                        .padding(.horizontal, WipelySpacing.xl)
                        .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .id(viewModel.currentStep)
            }

            // MARK: Navigation (unten)
            NavigationBar(
                canGoBack: viewModel.currentStep != .welcome,
                canGoNext: canGoNext,
                isLastStep: viewModel.isAtLastStep,
                onBack:   { viewModel.back() },
                onNext:   { viewModel.next() },
                onFinish: { viewModel.complete(settings: settings) }
            )
            .padding(WipelySpacing.l)
        }
        // Mindesthöhe passt auch auf die kleinste MacBook-Skalierung (1024 × 640).
        .frame(minWidth: 640, idealWidth: 760, minHeight: 580, idealHeight: 680)
    }

    @ViewBuilder
    private var stepContent: some View {
        switch viewModel.currentStep {
        case .welcome:    WelcomeStep()
        case .language:   LanguageStep()
        case .appearance: AppearanceStep()
        case .permission: PermissionStep()
        case .autostart:  AutostartStep()
        case .ready:      ReadyStep()
        }
    }


    // MARK: - Weiter-Button-Gate

    /// Step 2 (Permission) darf nur verlassen werden, wenn die Berechtigung
    /// tatsächlich erteilt ist. Alle anderen Steps sind frei passierbar.
    private var canGoNext: Bool {
        switch viewModel.currentStep {
        case .permission: return monitor.isGranted
        default:          return true
        }
    }
}


// MARK: - Schritt-Indikator

private struct StepIndicator: View {
    @Environment(\.wipelyAccent) private var accent

    let currentStep: OnboardingViewModel.Step

    var body: some View {
        HStack(spacing: WipelySpacing.s) {
            ForEach(OnboardingViewModel.Step.allCases, id: \.self) { step in
                Capsule()
                    .fill(fillColor(for: step))
                    .frame(height: 4)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "Schritt \(currentStep.displayIndex) von \(OnboardingViewModel.Step.totalCount)"
        )
    }

    private func fillColor(for step: OnboardingViewModel.Step) -> Color {
        if step.rawValue <= currentStep.rawValue {
            return accent
        } else {
            return WipelyColors.warmGray.opacity(0.3)
        }
    }
}


// MARK: - Navigation-Leiste

private struct NavigationBar: View {
    @Environment(\.wipelyAccent) private var accent

    let canGoBack: Bool
    let canGoNext: Bool
    let isLastStep: Bool
    let onBack: () -> Void
    let onNext: () -> Void
    let onFinish: () -> Void

    var body: some View {
        HStack {
            if canGoBack {
                Button("Zurück") { onBack() }
                    .controlSize(.large)
            }

            Spacer()

            if isLastStep {
                Button {
                    onFinish()
                } label: {
                    Text("Los geht's")
                        .padding(.horizontal, WipelySpacing.m)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .tint(accent)
            } else {
                Button {
                    onNext()
                } label: {
                    Text("Weiter")
                        .padding(.horizontal, WipelySpacing.m)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .disabled(!canGoNext)
            }
        }
    }
}


// MARK: - Step 1: Willkommen

private struct WelcomeStep: View {
    var body: some View {
        VStack(alignment: .leading, spacing: WipelySpacing.l) {
            Spacer()

            WipelyLogo(size: 96)
                .accessibilityHidden(true)

            Text("Willkommen bei Wipely")
                .font(.largeTitle).fontWeight(.semibold)

            Text("""
                Wipely sperrt Tastatur, Trackpad und Display deines MacBooks \
                kurz, damit du sie in Ruhe reinigen kannst — ohne \
                versehentliche Klicks, Tipper oder geöffnete Fenster.
                """)
                .font(.title3)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .wipelyReadableBody()

            Text("""
                Ein bewusster Moment, der dein Gerät sauber hält — und dir \
                eine kleine Pause schenkt.
                """)
                .font(WipelyFonts.tipText)
                .foregroundStyle(WipelyColors.warmGray)
                .fixedSize(horizontal: false, vertical: true)
                .wipelyReadableBody()

            Spacer()
            Spacer()
        }
    }
}


// MARK: - Step 2: Sprache

/// Sprach-Auswahl. Standard ist `.system` — respektiert macOS-Einstellung.
/// Eine manuelle Wahl schreibt den `AppleLanguages`-Override. Der Hinweis
/// weist darauf hin, dass die Änderung erst nach Neustart greift —
/// Apple's Bundle-Resource-Loader liest den Key nur einmal beim Launch.
private struct LanguageStep: View {
    @Environment(AppSettings.self) private var settings

    /// Fünf manuell wählbare Sprachen + System. Als horizontales Grid
    /// in zwei Zeilen — mehr als drei Karten in einer Zeile würden zu
    /// schmal werden und die Subtitles abschneiden.
    private let columns = [GridItem(.adaptive(minimum: 140), spacing: WipelySpacing.m)]

    var body: some View {
        @Bindable var bindableSettings = settings

        // Nur ein Spacer am Ende — kein Top-Spacer. Der Top-Spacer hätte
        // sich mit wachsendem Inhalt (Hinweistext bei Nicht-System-Auswahl)
        // zusammendrücken lassen und den Schritt-Indikator optisch
        // heranwandern lassen. So bleibt der Abstand oben stabil.
        VStack(alignment: .leading, spacing: WipelySpacing.l) {
            Text("Welche Sprache?")
                .font(.largeTitle).fontWeight(.semibold)
                .padding(.top, WipelySpacing.xl)

            Text("""
                Wipely spricht Deutsch, Englisch (UK), Französisch, Spanisch \
                und Italienisch. „System" übernimmt die Einstellung deines \
                Macs. Du kannst das später jederzeit in den Einstellungen \
                ändern.
                """)
                .font(.title3)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .wipelyReadableBody()

            LazyVGrid(columns: columns, spacing: WipelySpacing.m) {
                ForEach(PreferredLanguage.allCases) { lang in
                    LanguageCard(
                        language: lang,
                        isSelected: bindableSettings.preferredLanguage == lang
                    ) {
                        bindableSettings.preferredLanguage = lang
                    }
                }
            }

            if bindableSettings.preferredLanguage != .system {
                // `fixedSize(vertical: true)` erlaubt Mehrzeilen-Wrap auf
                // der verfügbaren Breite, statt horizontal abzuschneiden.
                // `wipelyReadableBody()` begrenzt die Lesebreite damit
                // längere Sätze lesbar bleiben.
                Text("Wichtig: Die gewählte Sprache wird erst nach einem Neustart von Wipely aktiv. In den Einstellungen kannst du später jederzeit wechseln — dort bieten wir direkt einen Neustart an.")
                    .font(.caption)
                    .foregroundStyle(WipelyColors.warmGray)
                    .fixedSize(horizontal: false, vertical: true)
                    .wipelyReadableBody()
            }

            Spacer()
        }
    }
}


/// Sprach-Karte. Klein, klickbar, mit Flaggen-Emoji als visueller Anker.
/// Emoji statt SF-Symbol, weil SF Symbols keine Landessprach-Icons
/// haben und ein farbiges Emoji hier intuitiver ist.
private struct LanguageCard: View {
    @Environment(\.wipelyAccent) private var accent

    let language: PreferredLanguage
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: WipelySpacing.s) {
                Text(flagEmoji)
                    .font(.system(size: 36))
                    .accessibilityHidden(true)

                Text(language.displayName)
                    .font(.headline)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(WipelySpacing.m)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(WipelyColors.warmGray.opacity(isSelected ? 0.18 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        isSelected ? accent : WipelyColors.warmGray.opacity(0.2),
                        lineWidth: isSelected ? 2 : 1
                    )
            )
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .animation(.easeInOut(duration: 0.15), value: isSelected)
        .accessibilityLabel(language.displayName)
        .accessibilityHint(isSelected ? "Aktuell ausgewählt" : "Zum Auswählen antippen")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var flagEmoji: String {
        switch language {
        case .system:  return "🌐"
        case .german:  return "🇩🇪"
        case .english: return "🇬🇧"
        case .french:  return "🇫🇷"
        case .spanish: return "🇪🇸"
        case .italian: return "🇮🇹"
        }
    }
}


// MARK: - Step 3: Erscheinungsbild

/// Hell/Dunkel-Auswahl. Drei Karten nebeneinander — visueller und
/// taktiler als ein Dropdown. Default ist `.system`; wer keine Auswahl
/// trifft, behält System-Verhalten. Änderungen greifen live (wegen
/// `.wipelyAppearance(...)` auf RootView), sodass der User sofort sieht,
/// wie sich das Onboarding und später die App anfühlen.
private struct AppearanceStep: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var bindableSettings = settings

        VStack(alignment: .leading, spacing: WipelySpacing.l) {
            Spacer()

            Text("Wie soll Wipely aussehen?")
                .font(.largeTitle).fontWeight(.semibold)

            Text("""
                Wähle Hell, Dunkel oder folge der macOS-Einstellung — und \
                pick dir ein Farbschema. Beides kannst du jederzeit in den \
                Einstellungen ändern.
                """)
                .font(.title3)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .wipelyReadableBody()

            HStack(spacing: WipelySpacing.m) {
                ForEach(AppearanceMode.allCases) { mode in
                    AppearanceCard(
                        mode: mode,
                        isSelected: bindableSettings.appearanceMode == mode
                    ) {
                        bindableSettings.appearanceMode = mode
                    }
                }
            }

            VStack(alignment: .leading, spacing: WipelySpacing.s) {
                Text("Farbschema")
                    .font(.headline)

                HStack(spacing: WipelySpacing.s) {
                    ForEach(Theme.allCases) { theme in
                        ThemePickerCard(
                            theme: theme,
                            isSelected: bindableSettings.theme == theme
                        ) {
                            bindableSettings.theme = theme
                        }
                    }
                }
            }
            .padding(.top, WipelySpacing.s)

            Spacer()
            Spacer()
        }
    }
}


/// Einzelne Theme-Karte. Klickbar, mit Icon, Name, Subtitle. Selected-
/// State bekommt Mint-Border + leicht eingefärbten Hintergrund — macht
/// die Auswahl haptisch klar ohne Radio-Buttons.
private struct AppearanceCard: View {
    @Environment(\.wipelyAccent) private var accent

    let mode: AppearanceMode
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button {
            onTap()
        } label: {
            VStack(spacing: WipelySpacing.s) {
                Image(systemName: mode.iconName)
                    .font(.system(size: 36))
                    .foregroundStyle(accent)
                    .frame(height: 44)
                    .accessibilityHidden(true)

                Text(mode.displayName)
                    .font(.headline)
                Text(mode.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(WipelySpacing.m)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(WipelyColors.warmGray.opacity(isSelected ? 0.18 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        isSelected ? accent : WipelyColors.warmGray.opacity(0.2),
                        lineWidth: isSelected ? 2 : 1
                    )
            )
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .animation(.easeInOut(duration: 0.15), value: isSelected)
        .accessibilityLabel("\(mode.displayName). \(mode.subtitle)")
        .accessibilityHint(isSelected ? "Aktuell ausgewählt" : "Zum Auswählen antippen")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}


// MARK: - Step 3: Berechtigung

private struct PermissionStep: View {
    @Environment(\.wipelyAccent) private var accent

    @Environment(AccessibilityPermissionMonitor.self) private var monitor

    var body: some View {
        VStack(alignment: .leading, spacing: WipelySpacing.l) {
            Spacer()

            Text("Eine kleine Berechtigung")
                .font(.largeTitle).fontWeight(.semibold)

            Text("""
                Damit Wipely die Tastatur und das Trackpad während der \
                Reinigung sperren kann, brauchen wir einmalig den Zugriff \
                auf die Bedienungshilfen.
                """)
                .font(.title3)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .wipelyReadableBody()

            if monitor.isGranted {
                // Fertig — grüner Haken + freundlicher Hinweis
                Label {
                    Text("Berechtigung erteilt — du kannst weiter.")
                } icon: {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(accent)
                }
                .font(.title3)
                .accessibilityLabel("Berechtigung erteilt. Weiter mit Klick auf Weiter.")
            } else {
                VStack(alignment: .leading, spacing: WipelySpacing.s) {
                    StepRow(number: 1, text: String(localized: "Klick auf \"Systemeinstellungen öffnen\" — Wipely steht dort bereits in der Liste."))
                    StepRow(number: 2, text: String(localized: "Schieb den Schalter neben Wipely auf \"An\"."))
                    StepRow(number: 3, text: String(localized: "Dieser Wizard erkennt die Freigabe automatisch."))
                }

                Button {
                    // Erzwingt den System-Prompt (registriert Wipely bei TCC),
                    // danach öffnen wir direkt die Bedienungshilfen-Seite.
                    // Die Register-Methode ist idempotent — wiederholt
                    // aufgerufen passiert nichts Schlimmes.
                    monitor.requestAccess()
                    monitor.openSystemSettings()
                } label: {
                    Label("Systemeinstellungen öffnen", systemImage: "gearshape")
                        .padding(.horizontal, WipelySpacing.m)
                        .padding(.vertical, WipelySpacing.s)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .accessibilityHint("Öffnet die Bedienungshilfen-Einstellungen. Wipely ist dort bereits eingetragen.")

                // Fallback: falls Wipely aus einem Grund nicht in der
                // Liste auftaucht (z.B. TCC-Cache-Problem), kann der User
                // es manuell per Drag-Drop aus dem Finder hinzufügen.
                Button {
                    monitor.revealAppInFinder()
                } label: {
                    Text("Wipely wird nicht angezeigt? Im Finder zeigen")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(accent)
                .accessibilityHint("Öffnet den Finder mit der Wipely-App, zum manuellen Hinzufügen per Plus-Button in den Systemeinstellungen.")
            }

            Spacer()
        }
        .task {
            // Beim ersten Öffnen des Permission-Steps: System-Prompt
            // triggern, damit Wipely unter macOS 13+ automatisch in der
            // TCC-Liste erscheint — der User muss dann nur den Schalter
            // umlegen, kein Drag-&-Drop mehr nötig.
            monitor.registerWithSystemIfNeeded()
        }
    }
}


// MARK: - Step 3: Autostart

private struct AutostartStep: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var bindableSettings = settings

        VStack(alignment: .leading, spacing: WipelySpacing.l) {
            Spacer()

            Text("Soll Wipely mit dem Mac starten?")
                .font(.largeTitle).fontWeight(.semibold)

            Text("""
                Dann ist die App immer im Hintergrund bereit, wenn du eine \
                kurze Reinigungspause einlegen möchtest. Du kannst das \
                jederzeit in den Einstellungen ändern.
                """)
                .font(.title3)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .wipelyReadableBody()

            Toggle(isOn: $bindableSettings.autostartEnabled) {
                Label("Automatisch mit macOS starten", systemImage: "power")
                    .font(.title3)
            }
            .toggleStyle(.switch)
            .controlSize(.large)
            .accessibilityHint("Registriert Wipely als Login-Item. Optional, jederzeit änderbar.")

            Spacer()
            Spacer()
        }
    }
}


// MARK: - Step 4: Bereit

private struct ReadyStep: View {
    var body: some View {
        VStack(alignment: .leading, spacing: WipelySpacing.l) {
            Spacer()

            Text("Alles bereit.")
                .font(.largeTitle).fontWeight(.semibold)

            Text("""
                Im Hauptfenster findest du den großen Mint-Button — ein Klick \
                startet deine erste Reinigung. Tastatur und Trackpad werden \
                kurz gesperrt, der Countdown läuft, und du kannst in Ruhe \
                wischen.
                """)
                .font(.title3)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .wipelyReadableBody()

            Text("""
                Zum vorzeitigen Beenden: Ladekabel kurz abziehen und wieder \
                einstecken.
                """)
                .font(WipelyFonts.tipText)
                .foregroundStyle(WipelyColors.warmGray)
                .fixedSize(horizontal: false, vertical: true)
                .wipelyReadableBody()

            Spacer()
            Spacer()
        }
    }
}


// MARK: - Step-Zeile (aus PermissionGateView übernommen, leicht abgewandelt)

private struct StepRow: View {
    @Environment(\.wipelyAccent) private var accent

    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: WipelySpacing.s) {
            Text("\(number)")
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(accent)
                .clipShape(Circle())
                .accessibilityHidden(true)

            Text(text)
                .font(WipelyFonts.tipText)
                .fixedSize(horizontal: false, vertical: true)
                .wipelyReadableBody()
                .accessibilityLabel("Schritt \(number): \(text)")
        }
    }
}


// MARK: - Preview

#Preview("Onboarding — Step 1") {
    let monitor = AccessibilityPermissionMonitor(
        provider: PreviewDeniedProvider(),
        pollingInterval: .seconds(60),
        autoStart: false
    )
    OnboardingView()
        .environment(AppSettings())
        .environment(monitor)
}

private struct PreviewDeniedProvider: AccessibilityPermissionProviding {
    func isGranted() -> Bool { false }
    func requestAccess() {}
    func openSystemSettings() {}
    func revealAppInFinder() {}
}
