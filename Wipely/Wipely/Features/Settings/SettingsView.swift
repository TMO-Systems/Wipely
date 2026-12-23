//
//  SettingsView.swift
//  Wipely › Features › Settings
//
//  Einstellungs-Fenster. Wird in WipelyApp über `Settings { ... }` als
//  macOS-Standard-Settings-Scene registriert und ist dann per `⌘,` vom
//  Hauptfenster aus zu öffnen.
//
//  STRUKTUR
//  Minimaler Form mit zwei Sektionen:
//    - Unlock-Methoden (Timer ist immer an, Ladekabel toggelbar)
//    - Starten & Beenden (Autostart)
//
//  PHASE 5+ ERWEITERUNGEN (nicht jetzt):
//  Preset-Dauer-Anpassung, Guidance-Level, Ambient-Audio, Chime.
//  Kommt nach User-Feedback.
//

import SwiftUI
import SwiftData
import AppKit
import UniformTypeIdentifiers
import os


struct SettingsView: View {

    @Bindable var settings: AppSettings

    @Environment(\.modelContext) private var modelContext
    @Environment(\.wipelyAccent) private var accent
    @Query(sort: \UserPreset.sortOrder) private var presets: [UserPreset]

    @State private var editingPreset: UserPreset?
    @State private var isEditingNew: Bool = false
    @State private var showResetConfirm: Bool = false

    /// Bietet nach einem Sprachwechsel den Neustart-Dialog an. `.onChange`
    /// feuert nur bei echten Value-Änderungen — initiales Render triggert
    /// nicht. Als `confirmationDialog` implementiert, weil `.alert` im
    /// macOS-Settings-Scene-Kontext unzuverlässig angezeigt wird.
    @State private var showLanguageRestartConfirm: Bool = false

    /// Snapshot des iCloud-Sync-Toggles zum Zeitpunkt des SettingsView-
    /// Aufbaus. Da SwiftData den `ModelContainer` einmalig konfiguriert
    /// und sein CloudKit-Setting nicht live umstellbar ist, müssen wir
    /// dem User explizit sagen: „Du hast es geändert — jetzt App
    /// neustarten." Wir vergleichen den aktuellen `settings.iCloudSyncEnabled`
    /// gegen diesen Snapshot, der beim ersten Render eingefroren wird.
    @State private var iCloudSyncSnapshotAtLaunch: Bool?

    /// Confirm-Dialog vor Backup-Import: der Vorgang ist destruktiv
    /// (überschreibt Sessions + Presets + Streak + Badges). Erst nach
    /// User-Bestätigung öffnen wir den File-Picker.
    @State private var showBackupImportConfirm: Bool = false

    /// Fehler-/Erfolgs-Meldung nach Backup-Operation. Nil = nichts anzuzeigen.
    @State private var backupResultMessage: String?


    var body: some View {
        Form {
            Section("Unlock-Methoden") {
                HStack {
                    Label("Timer-Ablauf", systemImage: "clock")
                    Spacer()
                    Text("Immer aktiv")
                        .foregroundStyle(.secondary)
                        .font(.callout)
                }

                Toggle(isOn: $settings.chargerCycleEnabled) {
                    Label("Ladekabel-Zyklus", systemImage: "cable.connector")
                }
                .accessibilityHint("Ob kurzes Abziehen und Wiedereinstecken des Ladekabels die Reinigung beendet")

                Text("Nur im Notfall: Ein-/Ausschalter lange gedrückt halten. Das schaltet den Mac aus, nicht gesicherte Änderungen gehen verloren.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, WipelySpacing.s)
            }

            Section {
                ForEach(presets) { preset in
                    // Die ganze Zeile ist klickbar — in einem Form-Row
                    // funktioniert das am zuverlässigsten mit einem
                    // HStack + `.contentShape` + `.onTapGesture`. Ein
                    // Button mit .plain-Style erfasst nur den Text-
                    // Bereich, nicht den Spacer und nicht Sub-Views
                    // wie das Built-In-Badge.
                    HStack {
                        Image(systemName: preset.iconName)
                            .foregroundStyle(accent)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(preset.name)
                            Text(preset.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if preset.isBuiltIn {
                            Text("Built-In")
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(WipelyColors.warmGray.opacity(0.2))
                                .clipShape(Capsule())
                        }
                        Image(systemName: "chevron.right")
                            .foregroundStyle(.tertiary)
                            .font(.caption)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        editingPreset = preset
                        isEditingNew = false
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(preset.name). \(preset.subtitle)\(preset.isBuiltIn ? ", Built-In" : "")")
                    .accessibilityHint("Modus bearbeiten")
                    .accessibilityAddTraits(.isButton)
                    .contextMenu {
                        if !preset.isBuiltIn {
                            Button(role: .destructive) {
                                modelContext.delete(preset)
                            } label: {
                                Label("Löschen", systemImage: "trash")
                            }
                        }
                    }
                }

                Button {
                    createNewPreset()
                } label: {
                    HStack {
                        Label("Neuen Modus anlegen", systemImage: "plus.circle")
                        Spacer()
                    }
                }

                Button {
                    importPreset()
                } label: {
                    HStack {
                        Label("Modus aus JSON importieren…", systemImage: "square.and.arrow.down")
                        Spacer()
                    }
                }
            } header: {
                Text("Meine Modi")
            } footer: {
                Text("Eigene Modi lassen sich frei benennen und mit Phasen konfigurieren. Built-In-Modi können angepasst, aber nicht gelöscht werden.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Starten & Beenden") {
                Toggle(isOn: $settings.autostartEnabled) {
                    Label("Automatisch mit macOS starten", systemImage: "power")
                }
                .accessibilityHint("Registriert Wipely als Login-Item beim Mac. Du kannst das auch in den Systemeinstellungen verwalten.")

                if settings.autostartEnabled {
                    Text("Wipely startet jetzt automatisch, wenn du dich bei macOS anmeldest.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Toggle(isOn: $settings.menuBarExtraEnabled) {
                    Label("Icon in der Menüleiste anzeigen", systemImage: "sparkles")
                }
                .accessibilityHint("Zeigt ein kleines Wipely-Icon in der macOS-Menüleiste. Klick öffnet das Hauptfenster.")

                // F-01 (Audit Tranche 5): GDPR-konformes Opt-Out für
                // automatische Update-Checks. Default ist an, weil
                // Sicherheits-Updates wichtig sind. Wer Datenverarbeitung
                // (HTTP-Call → IP + User-Agent) auch nur einmal pro Tag
                // vermeiden will, kann opt-outen — manuelle Checks per
                // Menü „Nach Updates suchen…" funktionieren weiter.
                Toggle(isOn: $settings.autoUpdateCheckEnabled) {
                    Label("Automatisch auf Updates prüfen", systemImage: "arrow.triangle.2.circlepath")
                }
                .onChange(of: settings.autoUpdateCheckEnabled) { _, _ in
                    // F-14: Sparkle muss die neue Präferenz live übernehmen,
                    // nicht erst nach App-Restart. Wir senden eine
                    // Notification, die der WipelyUpdater im Hintergrund
                    // beobachtet (keine direkte Abhängigkeit von hier auf
                    // den Updater).
                    NotificationCenter.default.post(
                        name: .wipelyAutoUpdatePreferenceChanged,
                        object: nil
                    )
                }
                .accessibilityHint("Wipely prüft alle 24 Stunden auf neue Versionen. Wenn aus, kannst du manuell über das Menü prüfen.")
            }

            Section {
                Button {
                    exportSessions(format: .csv)
                } label: {
                    HStack {
                        Label("Session-Log als CSV exportieren…", systemImage: "tablecells")
                        Spacer()
                    }
                }

                Button {
                    exportSessions(format: .json)
                } label: {
                    HStack {
                        Label("Session-Log als JSON exportieren…", systemImage: "curlybraces")
                        Spacer()
                    }
                }

                // Backup Export + Import nebeneinander — beide sind
                // gleichberechtigte Aktionen auf demselben JSON-Format.
                HStack(spacing: WipelySpacing.s) {
                    Button {
                        exportFullBackup()
                    } label: {
                        Label("Vollständiges Backup exportieren…", systemImage: "shippingbox.fill")
                    }

                    Button(role: .destructive) {
                        showBackupImportConfirm = true
                    } label: {
                        Label("Backup importieren…", systemImage: "tray.and.arrow.down.fill")
                    }
                }

                // Backup-Undo-Banner: nur sichtbar, wenn ein
                // Pre-Import-Snapshot existiert und jünger als 7 Tage ist.
                // Erlaubt dem User, einen versehentlichen Import
                // rückgängig zu machen.
                if let undoBanner = backupUndoBanner {
                    undoBanner
                }
            } header: {
                Text("Daten")
            } footer: {
                Text("Exportiert alle abgeschlossenen Reinigungen mit Datum, Modus, Dauer und Abschluss-Status. Das vollständige Backup enthält zusätzlich deine eigenen Modi, Streak, Badges und Einstellungen. Deine Daten gehören dir — kein Netzwerk, kein Tracking, einfach eine Datei auf deinem Mac.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }


            // MARK: - iCloud-Sync (versteckt 2026-04-27)
            //
            // Komplett aus der UI genommen, weil der Code-Pfad auf
            // macOS 26 nicht stabil ist: SwiftData ignoriert
            // `cloudKitDatabase: .none` und startet das Mirroring
            // automatisch, sobald die Entitlements + ein CloudKit-
            // kompatibles Schema da sind. Der erste Container-Setup
            // crasht dann zuverlässig auf der `coredata.cloudkit.queue`.
            //
            // Wiedereinführen: Self.iCloudSyncUIEnabled auf true setzen
            // + Entitlements wieder eintragen (siehe Wipely.entitlements).
            // Der ganze Toggle-/Restart-Code unten bleibt funktional —
            // nur unsichtbar.
            if false {
            Section {
                Toggle(isOn: $settings.iCloudSyncEnabled) {
                    Label("iCloud-Sync", systemImage: "icloud.fill")
                }
                .accessibilityHint("Synchronisiert dein Reinigungs-Log zwischen all deinen Macs, die in iCloud eingeloggt sind.")

                if settings.iCloudSyncEnabled {
                    Label("Aktiv beim nächsten App-Start", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(accent)
                        .font(.caption)
                }
            } header: {
                Text("iCloud")
            } footer: {
                VStack(alignment: .leading, spacing: WipelySpacing.s) {
                    Text("Wenn aktiviert, synchronisiert Wipely dein Reinigungs-Log zwischen all deinen Macs, die in derselben iCloud angemeldet sind. Andere Daten (Settings) bleiben lokal.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .wipelyReadableBody()

                    if iCloudSyncRequiresRestart {
                        HStack(spacing: WipelySpacing.s) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .foregroundStyle(accent)
                            Text("Änderung greift erst nach App-Neustart.")
                                .font(.caption)
                            Spacer(minLength: WipelySpacing.s)
                            Button("Jetzt neu starten") {
                                AppRelaunch.relaunch()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        .padding(WipelySpacing.s)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(accent.opacity(0.08))
                        )
                    }
                }
            }
            } // end if false (iCloud-Sync-UI versteckt)


            Section {
                Button(role: .destructive) {
                    showResetConfirm = true
                } label: {
                    Label("Alles zurücksetzen…", systemImage: "arrow.counterclockwise.circle")
                }
                .accessibilityHint("Löscht eigene Modi, Reinigungs-Log und Einstellungen.")
            } header: {
                Text("Zurücksetzen")
            } footer: {
                Text("Löscht alle eigenen Modi, das Reinigungs-Log und alle Einstellungen. Built-In-Modi werden neu erstellt. Das Onboarding startet beim nächsten Öffnen erneut.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker(selection: $settings.appearanceMode) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Label(mode.displayName, systemImage: mode.iconName)
                            .tag(mode)
                    }
                } label: {
                    Label("Erscheinungsbild", systemImage: "paintbrush")
                }
                .pickerStyle(.menu)
                .accessibilityHint("Hell, Dunkel oder folgt der macOS-Einstellung. Änderungen greifen sofort.")

                VStack(alignment: .leading, spacing: WipelySpacing.s) {
                    Label("Theme", systemImage: "swatchpalette")

                    HStack(spacing: WipelySpacing.s) {
                        ForEach(Theme.allCases) { theme in
                            ThemePickerCard(
                                theme: theme,
                                isSelected: settings.theme == theme
                            ) {
                                settings.theme = theme
                            }
                        }
                    }
                }
                .padding(.vertical, WipelySpacing.s)
            } header: {
                Text("Erscheinungsbild")
            } footer: {
                Text("Hell/Dunkel und Theme sind unabhängig voneinander. Alle Themes sind auf WCAG-2.2-AAA-Kontrast getestet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker(selection: $settings.preferredLanguage) {
                    ForEach(PreferredLanguage.allCases) { lang in
                        Text(lang.displayName).tag(lang)
                    }
                } label: {
                    Label("App-Sprache", systemImage: "character.bubble")
                }
                .pickerStyle(.menu)
            } header: {
                Text("Sprache")
            } footer: {
                // Beide Hinweise zusammen in den Footer — vermeidet den
                // merkwürdigen Abstand zwischen Picker-Row und separater
                // Text-Row in derselben Form-Section.
                VStack(alignment: .leading, spacing: WipelySpacing.s) {
                    Text("Nach Auswahl erscheint ein Dialog mit der Option, Wipely direkt neu zu starten, damit die neue Sprache sofort greift.")
                    Text("Verfügbar: Deutsch, Englisch (UK), Französisch, Spanisch und Italienisch.")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Section {
                VStack(alignment: .leading, spacing: WipelySpacing.s) {
                    Label("Wipely erfüllt WCAG 2.2 AAA", systemImage: "checkmark.seal.fill")
                        .font(.callout.weight(.medium))

                    Text("""
                        Kontraste erfüllen 7:1 oder besser (AAA), alle Texte \
                        skalieren mit Dynamic Type bis AX5, Reduce-Motion \
                        und Reduce-Transparency werden respektiert, \
                        VoiceOver kann die App vollständig bedienen, und \
                        Trackpad-Haptik begleitet jedes relevante Ereignis.
                        """)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .wipelyReadableBody()

                    Text("""
                        Wenn dir etwas auffällt, was wir noch verbessern \
                        können, schreib uns gerne über das Feedback-Menü.
                        """)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .wipelyReadableBody()
                }
                .padding(.vertical, WipelySpacing.s)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Barrierefreiheits-Statement: Wipely erfüllt WCAG 2.2 AAA.")
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 480, minHeight: 560)
        .navigationTitle("Einstellungen")
        .onAppear {
            // Beim ersten Sichtbar-Werden den iCloud-Sync-Wert einfrieren,
            // damit wir später erkennen können, ob der User ihn nach
            // App-Start verändert hat (→ App-Neustart nötig).
            if iCloudSyncSnapshotAtLaunch == nil {
                iCloudSyncSnapshotAtLaunch = settings.iCloudSyncEnabled
            }
        }
        .sheet(item: $editingPreset) { preset in
            PresetEditorView(
                preset: preset,
                isNew: isEditingNew,
                onDone: {
                    editingPreset = nil
                    isEditingNew = false
                }
            )
        }
        .confirmationDialog(
            "Alles wirklich zurücksetzen?",
            isPresented: $showResetConfirm,
            titleVisibility: .visible
        ) {
            Button("Ja, alles zurücksetzen", role: .destructive) {
                AppResetter.resetAll(context: modelContext, settings: settings)
                // UX-Feedback: Nach erfolgreichem Reset schließt sich das
                // Settings-Fenster automatisch. Der User sieht sofort die
                // frisch zurückgesetzte App (inkl. wieder aktivem
                // Onboarding), statt ein halb-leeres Settings-Fenster
                // vor einer leeren App zu sehen.
                closeSettingsWindow()
            }
            Button("Abbrechen", role: .cancel) { }
        } message: {
            Text("Das löscht alle eigenen Modi, dein Reinigungs-Log, Autostart- und Ladekabel-Einstellungen sowie den Onboarding-Status. Built-In-Modi (Schnellreinigung, Rundum-Pflege) werden neu erstellt. Diese Aktion kann nicht rückgängig gemacht werden.")
        }
        // Sprach-Änderung → Neustart-Dialog. `.onChange` feuert nur bei
        // echten Value-Änderungen (nicht beim initialen Render).
        .onChange(of: settings.preferredLanguage) { oldValue, newValue in
            guard oldValue != newValue else { return }
            showLanguageRestartConfirm = true
        }
        .confirmationDialog(
            "Sprache geändert — jetzt neu starten?",
            isPresented: $showLanguageRestartConfirm,
            titleVisibility: .visible
        ) {
            Button("Jetzt neu starten") {
                AppRelaunch.relaunch()
            }
            Button("Später", role: .cancel) { }
        } message: {
            Text("Die neue Sprache wird nach einem Neustart aktiv. Du kannst Wipely jetzt direkt neu starten oder später, wenn es dir passt.")
        }
        .confirmationDialog(
            "Backup importieren — bestehende Daten werden ersetzt",
            isPresented: $showBackupImportConfirm,
            titleVisibility: .visible
        ) {
            Button("Backup auswählen…", role: .destructive) {
                importFullBackup()
            }
            Button("Abbrechen", role: .cancel) { }
        } message: {
            Text("Beim Import werden alle aktuellen Sessions, eigenen Modi, Streak- und Badge-Daten überschrieben. Die Onboarding-Konfiguration bleibt unangetastet.")
        }
        .alert(
            backupResultMessage ?? "",
            isPresented: Binding(
                get: { backupResultMessage != nil },
                set: { if !$0 { backupResultMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { backupResultMessage = nil }
        }
    }


    // MARK: - Preset-Anlage

    /// Öffnet einen Open-Panel für eine JSON-Datei und versucht, daraus
    /// einen Preset zu importieren.
    private func importPreset() {
        let openPanel = NSOpenPanel()
        openPanel.allowedContentTypes = [.json]
        openPanel.allowsMultipleSelection = false
        openPanel.canChooseDirectories = false
        openPanel.title = String(localized: "Modus aus JSON importieren")

        guard openPanel.runModal() == .OK, let url = openPanel.url else {
            return
        }

        do {
            let data = try Data(contentsOf: url)
            let nextOrder = (presets.map(\.sortOrder).max() ?? 0) + 1
            let imported = try PresetPortability.importJSON(
                data: data,
                into: modelContext,
                nextSortOrder: nextOrder
            )
            try modelContext.save()
            // Direkt zum Edit öffnen, damit der User ggf. Namen/Icon
            // anpassen kann.
            editingPreset = imported
            isEditingNew = false
            WipelyLogger.persistence.info(
                "Preset-Import abgeschlossen: \(imported.name, privacy: .public)"
            )
        } catch {
            WipelyLogger.persistence.error(
                "Preset-Import fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
            // Fehler dem User sichtbar machen
            let alert = NSAlert()
            alert.messageText = String(localized: "Import fehlgeschlagen")
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            alert.runModal()
        }
    }

    /// Erstellt einen neuen Preset und öffnet ihn direkt im Editor.
    private func createNewPreset() {
        let newPreset = UserPreset(
            name: String(localized: "Neuer Modus"),
            subtitle: String(localized: "60 Sekunden · Tastatur"),
            iconName: "drop.fill",
            isBuiltIn: false,
            sortOrder: (presets.map(\.sortOrder).max() ?? 0) + 1
        )
        modelContext.insert(newPreset)
        let phase = UserPhaseStep(kind: .tastatur, duration: 60, order: 0)
        modelContext.insert(phase)
        phase.preset = newPreset
        editingPreset = newPreset
        isEditingNew = true
    }


    // MARK: - Export

    /// Holt alle Sessions aus SwiftData, sortiert nach Start-Datum,
    /// öffnet den Save-Panel und schreibt die Datei. Alle Schritte mit
    /// defensivem Error-Handling, damit ein Zicken am Ende nicht die
    /// Settings-UI abschießt — sondern in den Logs landet.
    private func exportSessions(format: SessionLogExporter.Format) {
        let sessions: [CleaningSession]
        do {
            var descriptor = FetchDescriptor<CleaningSession>(
                sortBy: [SortDescriptor(\.startedAt, order: .forward)]
            )
            descriptor.fetchLimit = nil
            sessions = try modelContext.fetch(descriptor)
        } catch {
            WipelyLogger.persistence.error(
                "Session-Export: Fetch fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
            return
        }

        let savePanel = NSSavePanel()
        savePanel.nameFieldStringValue = SessionLogExporter.suggestedFilename(format: format)
        savePanel.allowedContentTypes = format == .csv
            ? [.commaSeparatedText]
            : [.json]
        savePanel.canCreateDirectories = true
        savePanel.title = String(localized: "Session-Log exportieren")
        savePanel.message = String(
            localized: "Exportiert \(sessions.count) Einträge als \(format.rawValue.uppercased())."
        )

        guard savePanel.runModal() == .OK, let url = savePanel.url else {
            WipelyLogger.ui.info("Session-Export abgebrochen")
            return
        }

        do {
            let data: Data
            switch format {
            case .csv:
                data = Data(SessionLogExporter.exportCSV(sessions).utf8)
            case .json:
                data = try SessionLogExporter.exportJSON(sessions)
            }
            try data.write(to: url, options: .atomic)
            WipelyLogger.persistence.info(
                "Session-Log exportiert (\(format.rawValue, privacy: .public), \(sessions.count, privacy: .public) Einträge): \(url.path, privacy: .public)"
            )
        } catch {
            WipelyLogger.persistence.error(
                "Session-Export: Schreiben fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
        }
    }


    // MARK: - Vollständiges Backup

    /// Sammelt Sessions + Presets + Settings + Streak + Badges, encodiert
    /// als JSON-Archive und schreibt via NSSavePanel auf Platte. 
    private func exportFullBackup() {
        let sessions: [CleaningSession]
        do {
            var descriptor = FetchDescriptor<CleaningSession>(
                sortBy: [SortDescriptor(\.startedAt, order: .forward)]
            )
            descriptor.fetchLimit = nil
            sessions = try modelContext.fetch(descriptor)
        } catch {
            WipelyLogger.persistence.error(
                "Backup-Export: Session-Fetch fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
            backupResultMessage = String(localized: "Backup-Export fehlgeschlagen.")
            return
        }

        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0"

        let data: Data
        do {
            data = try BackupExporter.export(
                sessions: sessions,
                presets: Array(presets),
                settings: settings,
                appVersion: appVersion
            )
        } catch {
            WipelyLogger.persistence.error(
                "Backup-Export: Encode fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
            backupResultMessage = String(localized: "Backup-Export fehlgeschlagen.")
            return
        }

        let savePanel = NSSavePanel()
        savePanel.nameFieldStringValue = BackupExporter.suggestedFilename()
        savePanel.allowedContentTypes = [.json]
        savePanel.canCreateDirectories = true
        savePanel.title = String(localized: "Vollständiges Backup exportieren")
        savePanel.message = String(localized: "Speichert Sessions, Modi, Streak und Badges in einer JSON-Datei.")

        guard savePanel.runModal() == .OK, let url = savePanel.url else {
            WipelyLogger.ui.info("Backup-Export abgebrochen")
            return
        }

        do {
            try data.write(to: url, options: .atomic)
            WipelyLogger.persistence.info(
                "Backup exportiert: \(url.path, privacy: .public) (\(data.count, privacy: .public) Bytes)"
            )
            backupResultMessage = String(localized: "Backup gespeichert.")
        } catch {
            WipelyLogger.persistence.error(
                "Backup-Export: Schreiben fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
            backupResultMessage = String(localized: "Backup konnte nicht gespeichert werden.")
        }
    }


    /// Öffnet einen NSOpenPanel, lädt die JSON-Datei und delegiert das
    /// Decode + Apply an `BackupImporter`. Vorgang ist destruktiv —
    /// der Confirm-Dialog hat den User schon gewarnt.
    private func importFullBackup() {
        let openPanel = NSOpenPanel()
        openPanel.allowedContentTypes = [.json]
        openPanel.allowsMultipleSelection = false
        openPanel.canChooseDirectories = false
        openPanel.title = String(localized: "Backup importieren")
        openPanel.message = String(localized: "Wähle eine Wipely-Backup-JSON aus.")

        guard openPanel.runModal() == .OK, let url = openPanel.url else {
            WipelyLogger.ui.info("Backup-Import abgebrochen (kein File gewählt)")
            return
        }

        do {
            let data = try Data(contentsOf: url)
            try BackupImporter.importBackup(
                from: data,
                context: modelContext,
                settings: settings
            )
            WipelyLogger.persistence.info(
                "Backup importiert: \(url.path, privacy: .public)"
            )
            backupResultMessage = String(localized: "Backup wiederhergestellt.")
        } catch let error as BackupImporter.ImportError {
            WipelyLogger.persistence.error(
                "Backup-Import: \(String(describing: error), privacy: .public)"
            )
            backupResultMessage = error.errorDescription ?? String(localized: "Backup-Import fehlgeschlagen.")
        } catch {
            WipelyLogger.persistence.error(
                "Backup-Import: Lese-/Schreib-Fehler: \(String(describing: error), privacy: .public)"
            )
            backupResultMessage = String(localized: "Backup-Datei konnte nicht gelesen werden.")
        }
    }


    // MARK: - Backup-Undo

    /// Banner mit „Letzten Import rückgängig machen"-Button — nur sichtbar,
    /// solange ein Pre-Import-Snapshot existiert und jünger als 7 Tage ist.
    /// Analog zum Auto-Freeze-Undo: schmaler 7-Tage-Slot, danach gelten
    /// Imports als implizit akzeptiert.
    private var backupUndoBanner: AnyView? {
        guard settings.lastBackupSnapshotPath != nil,
              let snapshotAt = settings.lastBackupSnapshotAt,
              Date().timeIntervalSince(snapshotAt) < BackupImporter.undoWindow
        else { return nil }

        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        let dateLabel = formatter.string(from: snapshotAt)

        return AnyView(
            HStack(spacing: WipelySpacing.s) {
                Image(systemName: "arrow.uturn.backward")
                    .foregroundStyle(accent)
                Text("Letzter Backup-Import: \(dateLabel)")
                    .font(.caption)
                Spacer(minLength: WipelySpacing.s)
                Button("Rückgängig") {
                    undoLastBackupImport()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(WipelySpacing.s)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(accent.opacity(0.08))
            )
        )
    }

    /// Spielt den Pre-Import-Snapshot zurück. Bei Erfolg verschwindet
    /// der Banner; Fehler werden im üblichen `backupResultMessage`-Alert
    /// gezeigt.
    private func undoLastBackupImport() {
        do {
            try BackupImporter.undoLastImport(context: modelContext, settings: settings)
            backupResultMessage = String(localized: "Backup-Import rückgängig gemacht.")
        } catch let error as BackupImporter.ImportError {
            backupResultMessage = error.errorDescription ?? String(localized: "Rückgängig fehlgeschlagen.")
        } catch {
            backupResultMessage = String(localized: "Rückgängig fehlgeschlagen.")
        }
    }


    // MARK: - Fenster-Helfer

    /// Schließt das Settings-Fenster. `@Environment(\.dismiss)` funktioniert
    /// bei macOS' `Settings { ... }`-Scene nicht zuverlässig (kein
    /// Sheet-/NavigationStack-Kontext), deshalb gehen wir über die
    /// NSWindow-Liste. Zwei Strategien in Reihenfolge:
    ///   1. Key-Window — der User hat gerade in den Einstellungen geklickt,
    ///      also ist die Settings-Scene das aktive Fenster.
    ///   2. Fallback: Alle Windows durchgehen und den Settings-Window
    ///      am SwiftUI-Identifier erkennen.
    @MainActor
    /// True, wenn der User das iCloud-Toggle seit App-Start geändert hat.
    /// Solange die View noch keinen Snapshot hat (allererster Render),
    /// melden wir false — der Hinweis erscheint erst nach der ersten
    /// expliziten Toggle-Bewegung.
    private var iCloudSyncRequiresRestart: Bool {
        guard let snapshot = iCloudSyncSnapshotAtLaunch else { return false }
        return snapshot != settings.iCloudSyncEnabled
    }


    private func closeSettingsWindow() {
        // Kleine Verzögerung, damit die Reset-Nebenwirkungen (SwiftData-
        // Delete, UserDefaults-Wipe) im Event-Loop durchlaufen können,
        // bevor das Fenster verschwindet.
        DispatchQueue.main.async {
            if let key = NSApp.keyWindow, Self.looksLikeSettingsWindow(key) {
                key.performClose(nil)
                return
            }
            // Fallback: alle Fenster mit Settings-Identifier schließen.
            for window in NSApp.windows where Self.looksLikeSettingsWindow(window) {
                window.performClose(nil)
            }
        }
    }

    /// Heuristik: Ein NSWindow gilt als Settings-Fenster, wenn sein
    /// SwiftUI-Identifier „Settings" enthält ODER sein Titel mit den
    /// üblichen Lokalisierungen anfängt. Hält das Fallback robust gegen
    /// künftige Namens-Änderungen in SwiftUI's interner Scene-Bennenung.
    @MainActor
    private static func looksLikeSettingsWindow(_ window: NSWindow) -> Bool {
        if let id = window.identifier?.rawValue,
           id.lowercased().contains("settings") || id.lowercased().contains("preferences") {
            return true
        }
        // Titel sind lokalisiert — wir prüfen auf die bekannten Werte.
        let knownTitles: Set<String> = [
            "Einstellungen", "Settings", "Préférences", "Configuración",
            "Impostazioni", "Preferenze"
        ]
        return knownTitles.contains(window.title)
    }
}


// MARK: - Preview

#Preview {
    SettingsView(settings: AppSettings())
}
