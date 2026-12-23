//
//  PresetEditorView.swift
//  Wipely › Features › PresetEditor
//
//  Editor-Sheet für einen einzelnen Preset. Erlaubt:
//    - Name + Subtitle + Icon ändern
//    - Phasen hinzufügen/entfernen
//    - Phasen-Kind (Tastatur/Trackpad/Display) wählen
//    - Phasen-Dauer per Stepper (10 s-Schritte, 5–600 s)
//    - Reihenfolge via Move-Buttons (↑ / ↓) — kein Drag & Drop im MVP
//    - Reset-to-Default für Built-In-Presets
//
//  Built-Ins können editiert werden (der User ist Herr seiner Modi), aber
//  nicht gelöscht. User-Presets sind beliebig löschbar (aus der Listen-
//  Sektion heraus, nicht von hier).
//
//  ARCHITEKTUR
//  Das Sheet arbeitet direkt auf der übergebenen `UserPreset`-Instanz.
//  SwiftData reflektiert Änderungen live in der Query-Liste des Haupt-
//  fensters. Kein @State-Mirror-Buffer nötig — das vereinfacht den Code
//  und hat in der Praxis gereicht, weil der User entweder auf „Fertig"
//  oder auf „Verwerfen" (Delete + neu erstellen) klickt.
//

import SwiftUI
import SwiftData
import AppKit
import UniformTypeIdentifiers
import os


struct PresetEditorView: View {
    @Environment(\.wipelyAccent) private var accent


    @Bindable var preset: UserPreset

    /// Ob wir einen neuen Preset gerade bauen (true = „Anlegen"-Flow,
    /// Cancel soll den Preset wieder aus dem Kontext löschen).
    let isNew: Bool

    let onDone: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var showDeleteConfirm: Bool = false

    /// Eckradius des Gesamt-Sheet-Frames. Matcht macOS-Standard.
    private let sheetCornerRadius: CGFloat = 10

    var body: some View {
        VStack(spacing: 0) {
            header

            Form {
                Section("Name") {
                    TextField("Name", text: $preset.name)
                    TextField("Beschreibung", text: $preset.subtitle)
                    iconPicker
                }

                Section("Phasen") {
                    ForEach(preset.sortedPhases) { phase in
                        PhaseRow(
                            phase: phase,
                            canMoveUp: canMoveUp(phase),
                            canMoveDown: canMoveDown(phase),
                            onMoveUp: { movePhase(phase, by: -1) },
                            onMoveDown: { movePhase(phase, by: 1) },
                            onDelete: { deletePhase(phase) }
                        )
                    }

                    Button {
                        addPhase()
                    } label: {
                        Label("Phase hinzufügen", systemImage: "plus.circle")
                    }
                }

                if preset.isBuiltIn {
                    Section {
                        Button(role: .destructive) {
                            PresetSeeder.resetToDefault(preset, in: modelContext)
                        } label: {
                            Label("Auf Original-Werte zurücksetzen", systemImage: "arrow.uturn.backward")
                        }
                    } footer: {
                        Text("Stellt Name, Beschreibung und Phasen des Built-In-Presets wieder her.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else if !isNew {
                    // User-Presets können gelöscht werden. "isNew" ist
                    // ausgenommen, weil der "Verwerfen"-Knopf im Header
                    // in dem Fall denselben Zweck erfüllt.
                    Section {
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            Label("Modus löschen", systemImage: "trash")
                        }
                    } footer: {
                        Text("Löscht diesen Modus unwiderruflich. Built-In-Modi lassen sich nicht löschen, nur zurücksetzen.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)
        }
        .frame(minWidth: 520, minHeight: 520)
        .confirmationDialog(
            "Modus \"\(preset.name)\" wirklich löschen?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Löschen", role: .destructive) {
                modelContext.delete(preset)
                dismiss()
                onDone()
            }
            Button("Abbrechen", role: .cancel) { }
        } message: {
            Text("Der Modus wird sofort aus deiner Liste entfernt. Diese Aktion kann nicht rückgängig gemacht werden.")
        }
    }


    // MARK: - Header

    private var header: some View {
        HStack {
            if isNew {
                Button("Verwerfen") {
                    modelContext.delete(preset)
                    dismiss()
                    onDone()
                }
            } else {
                Button("Schließen") {
                    dismiss()
                    onDone()
                }
            }

            Spacer()

            Text(isNew ? "Neuer Modus" : "Modus bearbeiten")
                .font(.headline)

            Spacer()

            if !isNew {
                // Export-Button neben "Fertig" — funktioniert nur für
                // bereits gespeicherte Presets, weil wir sonst
                // möglicherweise Felder exportieren, die der User
                // gleich wieder verwirft.
                Button {
                    exportPreset()
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .help("Diesen Modus als JSON exportieren")
                .accessibilityLabel("Modus als JSON exportieren")
                .padding(.trailing, WipelySpacing.s)
            }

            Button("Fertig") {
                // Falls der Preset-Name leer blieb, defensiv auffangen.
                if preset.name.trimmingCharacters(in: .whitespaces).isEmpty {
                    preset.name = String(localized: "Neuer Modus")
                }
                dismiss()
                onDone()
            }
            .keyboardShortcut(.return, modifiers: [.command])
            .buttonStyle(.borderedProminent)
            .tint(accent)
        }
        .padding(WipelySpacing.m)
        .background(.bar)
    }


    // MARK: - Icon-Picker

    private var iconPicker: some View {
        Picker("Icon", selection: $preset.iconName) {
            ForEach(iconOptions, id: \.self) { name in
                Label(label(for: name), systemImage: name)
                    .tag(name)
            }
        }
    }

    /// Kuratierte Liste von SF-Symbolen, die thematisch zu Wipely passen.
    private var iconOptions: [String] {
        [
            "sparkles",
            "wand.and.stars",
            "drop.fill",
            "leaf.fill",
            "moonphase.waning.crescent",
            "bubbles.and.sparkles",
            "timer",
            "slider.horizontal.3",
        ]
    }

    private func label(for icon: String) -> String {
        switch icon {
        case "sparkles":                 return "Funkeln"
        case "wand.and.stars":           return "Zauberstab"
        case "drop.fill":                return "Tropfen"
        case "leaf.fill":                return "Blatt"
        case "moonphase.waning.crescent":return "Mondsichel"
        case "bubbles.and.sparkles":     return "Blasen"
        case "timer":                    return "Timer"
        case "slider.horizontal.3":      return "Regler"
        default:                         return icon
        }
    }


    // MARK: - Phasen-Manipulation

    private func canMoveUp(_ phase: UserPhaseStep) -> Bool {
        preset.sortedPhases.firstIndex(where: { $0.id == phase.id }) ?? 0 > 0
    }

    private func canMoveDown(_ phase: UserPhaseStep) -> Bool {
        let sorted = preset.sortedPhases
        guard let idx = sorted.firstIndex(where: { $0.id == phase.id }) else { return false }
        return idx < sorted.count - 1
    }

    private func movePhase(_ phase: UserPhaseStep, by offset: Int) {
        var sorted = preset.sortedPhases
        guard let idx = sorted.firstIndex(where: { $0.id == phase.id }) else { return }
        let newIdx = idx + offset
        guard newIdx >= 0, newIdx < sorted.count else { return }

        sorted.swapAt(idx, newIdx)
        for (i, p) in sorted.enumerated() {
            p.order = i
        }
    }

    private func deletePhase(_ phase: UserPhaseStep) {
        // Mindestens eine Phase muss bleiben, sonst kann der Preset nicht
        // gestartet werden.
        guard (preset.phases?.count ?? 0) > 1 else { return }
        modelContext.delete(phase)
        // Order kompaktieren, damit die Lücke nicht im Persistenz-Index bleibt
        for (i, p) in preset.sortedPhases.filter({ $0.id != phase.id }).enumerated() {
            p.order = i
        }
    }

    private func addPhase() {
        let newOrder = preset.phases?.count ?? 0
        let newPhase = UserPhaseStep(kind: .tastatur, duration: 60, order: newOrder)
        modelContext.insert(newPhase)
        newPhase.preset = preset
    }


    // MARK: - Export

    /// Schreibt den aktuellen Preset als JSON auf einen User-gewählten
    /// Pfad. Silent fail bei Dialog-Abbruch, Fehler landen im Log.
    private func exportPreset() {
        do {
            let data = try PresetPortability.exportJSON(preset: preset)

            let savePanel = NSSavePanel()
            savePanel.nameFieldStringValue = PresetPortability.suggestedFilename(for: preset)
            savePanel.allowedContentTypes = [.json]
            savePanel.canCreateDirectories = true
            savePanel.title = String(localized: "Modus als JSON exportieren")

            guard savePanel.runModal() == .OK, let url = savePanel.url else {
                return
            }

            try data.write(to: url, options: .atomic)
            WipelyLogger.persistence.info(
                "Preset-Export: \(self.preset.name, privacy: .public) → \(url.path, privacy: .public)"
            )
        } catch {
            WipelyLogger.persistence.error(
                "Preset-Export fehlgeschlagen: \(String(describing: error), privacy: .public)"
            )
        }
    }
}


// MARK: - Phasen-Zeile

private struct PhaseRow: View {

    @Bindable var phase: UserPhaseStep

    let canMoveUp: Bool
    let canMoveDown: Bool
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: WipelySpacing.s) {
            HStack {
                Picker("Art", selection: phaseKindBinding) {
                    Text("Tastatur").tag(Phase.tastatur)
                    Text("Trackpad").tag(Phase.trackpad)
                    Text("Display").tag(Phase.display)
                }
                .labelsHidden()

                Spacer()

                // WCAG 2.5.5 (AAA): Target-Size mind. 44×44 pt. Per
                // `.frame(minWidth: 44, minHeight: 44)` + `.contentShape`
                // erweitern wir die klickbare Fläche auf den Standard.
                HStack(spacing: WipelySpacing.s) {
                    Button {
                        onMoveUp()
                    } label: {
                        Image(systemName: "arrow.up")
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .disabled(!canMoveUp)
                    .accessibilityLabel("Phase nach oben verschieben")

                    Button {
                        onMoveDown()
                    } label: {
                        Image(systemName: "arrow.down")
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .disabled(!canMoveDown)
                    .accessibilityLabel("Phase nach unten verschieben")

                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Image(systemName: "trash")
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Phase löschen")
                }
            }

            Stepper(
                value: $phase.duration,
                in: 5...600,
                step: 5
            ) {
                Text("\(Int(phase.duration)) Sekunden")
                    .monospacedDigit()
            }
        }
        .padding(.vertical, WipelySpacing.s)
    }

    private var phaseKindBinding: Binding<Phase> {
        Binding(
            get: { phase.kind },
            set: { phase.kind = $0 }
        )
    }
}


// MARK: - Preview

#Preview("Neuer Modus") {
    // Preview-Code läuft nur in Xcode (Canvas / Preview-Server),
    // nie im Produktiv-Binary. Trotzdem vermeiden wir `try!` —
    // wenn das Schema-Setup mal kaputt geht, soll die Preview eine
    // verständliche Fehler-Meldung zeigen statt zu crashen.
    do {
        let container = try ModelContainer(
            for: UserPreset.self, UserPhaseStep.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let preset = UserPreset(name: "Mein Modus", subtitle: "Beschreibung", iconName: "drop.fill")
        container.mainContext.insert(preset)
        let phase = UserPhaseStep(kind: .tastatur, duration: 45, order: 0)
        container.mainContext.insert(phase)
        phase.preset = preset

        return AnyView(
            PresetEditorView(preset: preset, isNew: true, onDone: {})
                .modelContainer(container)
        )
    } catch {
        return AnyView(
            Text("Preview-ModelContainer fehlgeschlagen:\n\(error.localizedDescription)")
                .foregroundStyle(.red)
                .padding()
        )
    }
}
