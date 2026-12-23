//
//  MainWindowView.swift
//  Wipely › Features › MainWindow
//
//  Hauptfenster. Zeigt zwei Preset-Karten (Schnellreinigung, Rundum-Pflege),
//  einen Start-Button und — während einer aktiven Reinigung — ein Overlay
//  über das ganze Fenster (Fullscreen-Mode).
//
//  Architektur (ZStack):
//    1. Base: Preset-Karten + Start-Button
//    2. Overlay-Layer (nur während aktiver Reinigung), verzweigt nach
//       currentMode (.quickClean → LiquidGlass/Pure-Black je overlayMode,
//       .fullClean → FullCleanOverlayView)
//

import SwiftUI
import SwiftData


struct MainWindowView: View {

    /// Der Shared-ViewModel wird in `WipelyApp` als @State gehalten und
    /// per Environment durchgereicht — damit kann auch das MenuBarExtra
    /// darauf zugreifen.
    @Environment(MainWindowViewModel.self) private var viewModel
    @State private var yearInReviewViewModel = YearInReviewViewModel()
    @State private var showInfiniteConfirm: Bool = false

    @Environment(\.modelContext) private var modelContext
    @Environment(AppSettings.self) private var appSettings
    @Environment(BadgeUnlockNotifier.self) private var badgeNotifier

    /// Alle Presets aus SwiftData — Built-In + User-erstellt, sortiert nach
    /// `sortOrder`. Seit M5-Preset-Editor.
    @Query(sort: \UserPreset.sortOrder) private var presets: [UserPreset]

    /// Session-Count für den Empty-State. Wir fetchen nur `startedAt`,
    /// nicht das ganze Model — spart Payload für den Count-Check.
    @Query private var sessions: [CleaningSession]

    /// Haupt-Content-Padding, das mit Dynamic Type skaliert.
    /// Bei aktivierter Accessibility-Schriftgröße (z.B. AX5) wächst der
    /// Abstand mit, damit der Text nicht an die Fensterkante anschlägt.
    @ScaledMetric(relativeTo: .body) private var contentPadding: CGFloat = 48

    /// Theme-gesteuerte Accent-Color — wird vom Environment geliefert
    /// und wechselt live, wenn der User das Theme in den Settings
    /// umstellt.
    @Environment(\.wipelyAccent) private var accent

    /// Live berechnete Streak-Zahl für das `StreakBadge` im Header. Wir
    /// rufen den `StreakCalculator` direkt aus den `@Query`-Sessions —
    /// das hält den Pill bei jeder neuen Session aktuell, ohne dass wir
    /// einen Observer-Boilerplate brauchen.
    private var currentStreakForBadge: Int {
        StreakCalculator.compute(
            from: sessions,
            previouslyFrozen: appSettings.streakFrozenDays,
            freezesAvailable: appSettings.streakFreezesAvailable
        ).current
    }

    var body: some View {
        // @Bindable-Wrapper, damit wir $yirVM.isPresented als Binding
        // für den Sheet-Modifier benutzen können. @State allein gibt uns
        // bei Reference-Types kein projected-value-Binding.
        @Bindable var yirVM = yearInReviewViewModel

        return ZStack {
            // MARK: Base-Layer
            // ScrollView, damit bei Dynamic Type (AX5 / Low-Vision), bei
            // sichtbaren Debug-Buttons oder bei kleineren Fenstern der
            // Inhalt nicht am unteren Rand abschneidet. Der Scrollbalken
            // bleibt bei normalem Inhalt unsichtbar (SwiftUI blendet ihn
            // automatisch aus, wenn nichts zu scrollen ist).
            ScrollView {
                VStack(alignment: .leading, spacing: WipelySpacing.l) {

                HStack(alignment: .center, spacing: WipelySpacing.m) {
                    WipelyLogo(size: 56)
                    VStack(alignment: .leading, spacing: WipelySpacing.s) {
                        Text("Wipely")
                            .font(.largeTitle).fontWeight(.semibold)
                        Text("Wähle ein Preset, um dein MacBook zu reinigen.")
                            .font(WipelyFonts.tipText)
                            .foregroundStyle(WipelyColors.warmGray)
                    }
                    Spacer()
                    // Streak-Pill: rein-funktional, Klick öffnet das
                    // Statistik-Fenster. Der Streak ist ein
                    // zentraler Engagement-Anker.
                    StreakBadge(currentStreak: currentStreakForBadge)
                }

                // Empty State für First-Run-User: kleiner freundlicher
                // Willkommens-Hinweis, solange noch keine abgeschlossene
                // Reinigung im Log steht. Verschwindet automatisch, sobald
                // die erste Session gespeichert ist.
                if sessions.isEmpty {
                    Label("Deine erste Reinigung wartet.", systemImage: "sparkles")
                        .font(WipelyFonts.tipText)
                        .foregroundStyle(accent)
                        .padding(WipelySpacing.m)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(accent.opacity(0.10))
                        )
                        .accessibilityLabel("Deine erste Reinigung wartet. Wähle ein Preset und tippe auf Reinigung starten, wenn du bereit bist.")
                }

                // Preset-Karten — dynamisch aus SwiftData-Query, tap to select
                VStack(spacing: WipelySpacing.m) {
                    ForEach(presets) { preset in
                        PresetCard(
                            preset: preset,
                            isSelected: viewModel.selectedPreset?.id == preset.id
                        )
                        .onTapGesture {
                            viewModel.selectedPreset = preset
                        }
                        .accessibilityAddTraits(
                            viewModel.selectedPreset?.id == preset.id ? [.isSelected] : []
                        )
                    }
                }

                // Start-Button — Haupt-CTA
                Button {
                    viewModel.startCleaning()
                } label: {
                    Text("Reinigung starten")
                        .font(.title3.weight(.medium))
                        .padding(.vertical, WipelySpacing.s)
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .disabled(!viewModel.canStart || viewModel.selectedPreset == nil)
                .accessibilityLabel("Reinigung starten")
                .accessibilityHint(viewModel.selectedPreset.map { "Startet \($0.name)" } ?? "Kein Preset ausgewählt")

                // Unendlichkeits-Modus — dezenter Secondary-Button, damit
                // er nicht versehentlich angetippt wird. Der eigentliche
                // Start geht erst nach Confirm-Dialog.
                Button {
                    showInfiniteConfirm = true
                } label: {
                    Label("Unendlichkeits-Modus", systemImage: "infinity")
                        .font(.callout)
                        .padding(.vertical, WipelySpacing.s)
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.regular)
                .buttonStyle(.bordered)
                .disabled(!viewModel.canStart)
                .accessibilityHint("Sperrt Tastatur und Trackpad unbegrenzt. Nur via Ladekabel-Zyklus zu beenden.")

                #if DEBUG
                Divider().padding(.vertical, WipelySpacing.s)

                HStack(spacing: WipelySpacing.s) {
                    Button {
                        viewModel.runDebugBlockTest()
                    } label: {
                        Label("Mini (5s)", systemImage: "hammer.fill")
                            .font(.callout)
                    }
                    .controlSize(.regular)
                    .buttonStyle(.bordered)
                    .disabled(!viewModel.canStart)
                    .accessibilityLabel("Debug: Mini-Reinigung mit 5 Sekunden Dauer starten")

                    Button {
                        viewModel.runDebugDisplayPhaseTest()
                    } label: {
                        Label("Display (10s)", systemImage: "display")
                            .font(.callout)
                    }
                    .controlSize(.regular)
                    .buttonStyle(.bordered)
                    .disabled(!viewModel.canStart)
                    .accessibilityLabel("Debug: Display-Phase alleine für 10 Sekunden testen")

                    Button {
                        viewModel.runDebugFullCleanTest()
                    } label: {
                        Label("FullClean (15s)", systemImage: "wand.and.stars")
                            .font(.callout)
                    }
                    .controlSize(.regular)
                    .buttonStyle(.bordered)
                    .disabled(!viewModel.canStart)
                    .accessibilityLabel("Debug: Rundum-Pflege-Speed-Variante, 5 Sekunden pro Phase")

                    Button {
                        WipelyLogoExporter.exportAllSizes()
                    } label: {
                        Label("Icons", systemImage: "square.and.arrow.down.on.square")
                            .font(.callout)
                    }
                    .controlSize(.regular)
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Debug: App-Icon-PNGs auf den Desktop exportieren")
                }
                #endif

                Spacer()
                }  // VStack
                .padding(contentPadding)
            }  // ScrollView

            // MARK: Overlay-Layer
            if viewModel.isCleaningActive {
                overlayForCurrentState
                    .transition(.opacity)
            }

            // MARK: Abschluss-Moment (M3.4)
            // Schwebt mittig über dem Hauptfenster, sobald eine Reinigung
            // erfolgreich abgeschlossen wurde. Blockt nichts und verschwindet
            // nach 2.5s von selbst.
            CompletionMomentView(viewModel: viewModel.completionMomentViewModel)

            // MARK: Badge-Unlock-Toast (M5.1.1)
            // Slide-In am unteren Rand, sobald ein neues Badge live
            // freigeschaltet wird. Auto-Dismiss nach 3 s, dann
            // gegebenenfalls das nächste aus der Queue.
            if let pending = badgeNotifier.pendingBadge {
                VStack {
                    Spacer()
                    BadgeUnlockToast(badge: pending) {
                        badgeNotifier.dismissCurrent()
                    }
                    .id(pending.rawValue)  // erzwingt View-Recreation pro Badge → onAppear feuert neu
                    .padding(.bottom, WipelySpacing.l)
                }
                .frame(maxWidth: .infinity)
                .allowsHitTesting(false)   // Toast soll unter UI nicht blockieren
                .transition(.opacity)
            }
        }
        .frame(minWidth: 620, minHeight: 560, alignment: .topLeading)
        .animation(.easeInOut(duration: 0.2), value: viewModel.isCleaningActive)
        .onAppear {
            // Built-In-Presets sicherstellen (idempotent).
            PresetSeeder.seedIfNeeded(context: modelContext)

            let store = SwiftDataSessionStore(context: modelContext)
            viewModel.configure(
                sessionStore: store,
                settings: appSettings,
                badgeNotifier: badgeNotifier
            )
            // Default-Auswahl: erstes Preset nach sortOrder (= Schnellreinigung
            // als Built-In 0), oder gar nichts wenn die DB noch zickt.
            if viewModel.selectedPreset == nil {
                viewModel.selectedPreset = presets.first
            }
            // Nach Permission-Onboarding prüfen, ob ein Jahresrückblick
            // fällig ist. Silent no-op, wenn der User den Rückblick für's
            // aktuelle Kalenderjahr schon gesehen hat.
            yearInReviewViewModel.showIfDue(sessionStore: store, settings: appSettings)
        }
        .onChange(of: presets) { _, newValue in
            // Wenn die Query später nochmal Ergebnisse liefert (z.B. nach
            // Seeder-Save), initiale Auswahl nachziehen.
            if viewModel.selectedPreset == nil {
                viewModel.selectedPreset = newValue.first
                return
            }
            // Wenn der aktuell ausgewählte Preset gerade gelöscht wurde,
            // ist seine ID nicht mehr in der Liste. Fallback auf den ersten
            // verbliebenen, damit der Start-Button nicht ins Leere zeigt.
            let currentID = viewModel.selectedPreset?.id
            if let id = currentID, !newValue.contains(where: { $0.id == id }) {
                viewModel.selectedPreset = newValue.first
            }
        }
        .sheet(isPresented: $yirVM.isPresented) {
            if let stats = yearInReviewViewModel.statistics {
                YearInReviewView(
                    statistics: stats,
                    onDismiss: { yearInReviewViewModel.dismiss(settings: appSettings) }
                )
            }
        }
        .confirmationDialog(
            "Unendlichkeits-Modus starten?",
            isPresented: $showInfiniteConfirm,
            titleVisibility: .visible
        ) {
            Button("Ja, unbegrenzt sperren", role: .destructive) {
                viewModel.startInfiniteClean()
            }
            Button("Abbrechen", role: .cancel) { }
        } message: {
            Text("Wipely sperrt Tastatur und Trackpad unbegrenzt. Entsperren geht in diesem Modus NUR, indem du das Ladekabel kurz abziehst und wieder einsteckst — unabhängig von deinen Einstellungen. Nur im Notfall: Ein-/Ausschalter lange gedrückt halten. Das schaltet den Mac aus, nicht gesicherte Änderungen gehen verloren.")
        }
    }

    /// Wählt den passenden Overlay-View basierend auf aktuellem Mode.
    /// Für QuickClean: LiquidGlass oder Pure-Black je overlayMode.
    /// Für FullClean: der FullCleanOverlayView, der intern selbst
    /// zwischen den Hintergründen wechselt.
    @ViewBuilder
    private var overlayForCurrentState: some View {
        switch viewModel.currentMode {
        case .fullClean:
            FullCleanOverlayView(viewModel: viewModel.fullCleanViewModel)
        case .quickClean:
            switch viewModel.overlayMode {
            case .liquidGlass:
                LiquidGlassOverlayView(viewModel: viewModel.quickCleanViewModel)
            case .pureBlack:
                BlackOverlayView(viewModel: viewModel.quickCleanViewModel)
            }
        case .infinite:
            InfiniteCleanOverlayView(viewModel: viewModel.infiniteCleanViewModel)
        case .none:
            EmptyView()
        }
    }
}


// MARK: - Preset-Card (file-private Sub-View)

private struct PresetCard: View {
    let preset: UserPreset
    let isSelected: Bool

    /// Icon-Größe skaliert mit Dynamic Type, damit Low-Vision-Modus
    /// das Symbol auch größer rendert.
    @ScaledMetric(relativeTo: .title) private var iconSize: CGFloat = 40

    /// Theme-gesteuerte Accent-Color für Icon + Border.
    @Environment(\.wipelyAccent) private var accent

    var body: some View {
        HStack(alignment: .top, spacing: WipelySpacing.m) {
            Image(systemName: preset.iconName)
                .font(.system(size: iconSize))
                .foregroundStyle(accent)
                .frame(minWidth: 56, alignment: .center)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: WipelySpacing.s) {
                Text(preset.name)
                    .font(.title2.weight(.medium))
                Text(preset.subtitle)
                    .font(WipelyFonts.tipText)
                    .foregroundStyle(WipelyColors.warmGray)
            }

            Spacer()
        }
        .padding(WipelySpacing.l)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(WipelyColors.warmGray.opacity(isSelected ? 0.14 : 0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(
                    isSelected ? accent : WipelyColors.warmGray.opacity(0.2),
                    lineWidth: isSelected ? 2 : 1
                )
        )
        .animation(.easeInOut(duration: 0.15), value: isSelected)
        .contentShape(Rectangle())  // ganze Karte klickbar
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(preset.name). \(preset.subtitle)")
        .accessibilityHint(isSelected
            ? "Aktuell ausgewählt"
            : "Zum Auswählen antippen"
        )
        .accessibilityAddTraits(.isButton)
    }
}


#Preview("Hauptfenster") {
    MainWindowView()
        .environment(AppSettings())
}
