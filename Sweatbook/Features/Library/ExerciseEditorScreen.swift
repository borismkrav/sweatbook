import SwiftData
import SwiftUI

/// 07 New exercise — or editing an existing one. Edits a draft; Save writes it, Cancel asks
/// before discarding changes. Edits to a library exercise show in every workout that uses it.
struct ExerciseEditorScreen: View {
    let exerciseID: PersistentIdentifier?
    /// Called with the new exercise after it's created (when picking from Build workout).
    var onCreate: ((Exercise) -> Void)?

    @Environment(\.modelContext) private var context

    var body: some View {
        let existing = exerciseID.flatMap { context.model(for: $0) as? Exercise }
        ExerciseForm(exercise: existing, onCreate: onCreate)
    }
}

/// The editable fields of an exercise.
private struct ExerciseDraft: Equatable {
    var name = ""
    var groupKey: String?
    var equipmentKind: EquipmentKind = .barbell
    var equipment: PersistentIdentifier?
    var tracking: TrackingType = .weightReps
    var restSeconds: Int?

    init() {}

    init(_ exercise: Exercise) {
        name = exercise.name
        groupKey = exercise.muscleGroup?.key
        equipmentKind = exercise.equipmentKind
        equipment = exercise.equipment?.persistentModelID
        tracking = exercise.tracking
        restSeconds = exercise.defaultRestSeconds
    }
}

private struct ExerciseForm: View {
    let exercise: Exercise?
    let onCreate: ((Exercise) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \MuscleGroup.sortOrder) private var groups: [MuscleGroup]
    @Query private var profiles: [UserProfile]

    @State private var draft: ExerciseDraft
    @State private var sheet: Sheet?
    @State private var pickingEquipment = false
    @State private var confirmingDiscard = false
    @State private var confirmingDelete = false

    private enum Sheet: String, Identifiable {
        case group, kind, rest
        var id: Self { self }
    }

    init(exercise: Exercise?, onCreate: ((Exercise) -> Void)?) {
        self.exercise = exercise
        self.onCreate = onCreate
        _draft = State(initialValue: exercise.map { ExerciseDraft($0) } ?? ExerciseDraft())
    }

    private var original: ExerciseDraft { exercise.map { ExerciseDraft($0) } ?? ExerciseDraft() }
    private var hasChanges: Bool { draft != original }
    private var trimmedName: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSave: Bool { !trimmedName.isEmpty && draft.groupKey != nil }
    private var defaultRest: Int { profiles.first?.defaultRestSeconds ?? 120 }

    private var selectedEquipment: Equipment? {
        draft.equipment.flatMap { context.model(for: $0) as? Equipment }
    }

    var body: some View {
        SBScreen {
            SBHeader(title: exercise == nil ? String(localized: "New exercise") : String(localized: "Edit exercise")) {
                Button(String(localized: "Cancel"), action: cancel)
                    .buttonStyle(SBTextButtonStyle(color: SBColor.textMuted))
            } trailing: {
                // Editing saves from the button above Delete exercise instead.
                if exercise == nil {
                    Button(String(localized: "Save"), action: save)
                        .buttonStyle(SBTextButtonStyle(color: canSave ? SBColor.accent : SBColor.textMuted))
                        .disabled(!canSave)
                        .accessibilityHint(canSave ? "" : String(localized: "Add a name and muscle group first"))
                }
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                nameSection.padding(.top, SBSpace.s24)
                groupSection.padding(.top, SBLayout.sectionGap)
                equipmentSection.padding(.top, SBLayout.sectionGapLarge)
                trackingSection.padding(.top, SBLayout.sectionGapLarge)
                if exercise != nil {
                    saveButton.padding(.top, SBLayout.sectionGapLarge)
                    deleteButton
                }
            }
        }
        .swipeBackLocked(hasChanges)
        .sbSheet(item: $sheet) { sheet in sheetContent(sheet) }
        .navigationDestination(isPresented: $pickingEquipment) {
            EquipmentPicker(selection: selectedEquipment) { item in
                draft.equipment = item?.persistentModelID
                if let item { draft.equipmentKind = Self.kind(for: item.category, current: draft.equipmentKind) }
            }
            .sbPushTransition()
        }
        .confirmationDialog(String(localized: "Discard this exercise?"), isPresented: $confirmingDiscard,
                            titleVisibility: .visible) {
            Button(String(localized: "Discard changes"), role: .destructive) { dismiss() }
            Button(String(localized: "Keep editing"), role: .cancel) {}
        }
        .confirmationDialog(String(localized: "Delete \(draft.name)?"), isPresented: $confirmingDelete,
                            titleVisibility: .visible) {
            Button(String(localized: "Delete exercise"), role: .destructive, action: archive)
        } message: {
            Text("It leaves the library. Workouts that use it and their history stay as they are.")
        }
    }

    // MARK: Sections

    private var nameSection: some View {
        VStack(alignment: .leading, spacing: SBSpace.s6) {
            Text("Name").sbText(.eyebrow)
            TextField("", text: $draft.name, prompt: Text("Exercise name").foregroundStyle(SBColor.textMuted))
                .sbText(.heading)
                .tint(SBColor.accent)
                .frame(minHeight: SBSize.Control.field)
                .submitLabel(.done)
                .accessibilityLabel(String(localized: "Name"))
        }
    }

    private var groupSection: some View {
        SBSection(title: String(localized: "Muscle group")) {
            SBDisclosureRow(
                groups.first { $0.key == draft.groupKey }?.name ?? String(localized: "Choose a muscle group"),
                opensSheet: true,
                muted: draft.groupKey == nil
            ) { sheet = .group }
        }
    }

    private var equipmentSection: some View {
        SBSection(title: String(localized: "Equipment")) {
                SBDisclosureRow(String(localized: "Type"), summary: draft.equipmentKind.label.uppercased(), summaryIsValue: true,
                                opensSheet: true) { sheet = .kind }
                Button { pickingEquipment = true } label: {
                    HStack(spacing: SBSpace.s14) {
                        SBIconView(.equipment, size: SBSize.Icon.m, color: SBColor.accent)
                        VStack(alignment: .leading, spacing: SBSpace.s4) {
                            Text(selectedEquipment?.name ?? String(localized: "From my gym"))
                                .sbText(.itemTitle, color: selectedEquipment == nil ? SBColor.textMuted : SBColor.text)
                            Text(selectedEquipment?.category.label ?? String(localized: "Optional")).sbText(.meta)
                        }
                        Spacer(minLength: 0)
                        SBIconView(.chevronRight, color: SBColor.textMuted)
                    }
                    .frame(minHeight: SBSize.Control.rowXLarge)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SBPressStyle())
                .accessibilityLabel(selectedEquipment.map { String(localized: "Equipment from my gym: \($0.name). Change") }
                    ?? String(localized: "Choose equipment from my gym"))
        }
    }

    private var trackingSection: some View {
        SBSection(title: String(localized: "Tracking")) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: SBLayout.chipGap),
                                    GridItem(.flexible(), spacing: SBLayout.chipGap)],
                          spacing: SBLayout.chipGap) {
                    ForEach(TrackingType.allCases, id: \.self) { option in
                        Button { draft.tracking = option } label: {
                            Text(option.label)
                                .sbText(.buttonSmall, color: option == draft.tracking ? SBColor.onAccent : SBColor.textMuted)
                                .frame(maxWidth: .infinity, minHeight: SBSize.Control.compact)
                                .background {
                                    RoundedRectangle(cornerRadius: SBRadius.box)
                                        .fill(option == draft.tracking ? SBColor.accent : .clear)
                                }
                                .overlay {
                                    RoundedRectangle(cornerRadius: SBRadius.box)
                                        .strokeBorder(option == draft.tracking ? SBColor.accent : SBColor.line,
                                                      lineWidth: SBStroke.hairline)
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(SBPressStyle(scales: true))
                        .animation(SBMotion.standard, value: draft.tracking)
                        .accessibilityAddTraits(option == draft.tracking ? .isSelected : [])
                    }
                }
                .padding(.vertical, SBLayout.groupPadding)
                .sensoryFeedback(.selection, trigger: draft.tracking)
                SBDisclosureRow(String(localized: "Default rest"), summary: Format.rest(seconds: draft.restSeconds ?? defaultRest).uppercased(),
                                summaryIsValue: true, opensSheet: true) { sheet = .rest }
        }
    }

    /// A disabled primary button names what's missing in its label (DESIGN.md §6).
    private var saveButton: some View {
        Button(saveLabel, action: save)
            .buttonStyle(.sbPrimary)
            .disabled(!canSave)
    }

    private var saveLabel: String {
        if trimmedName.isEmpty { return String(localized: "Add a name to save") }
        if draft.groupKey == nil { return String(localized: "Pick a muscle group to save") }
        return String(localized: "Save")
    }

    private var deleteButton: some View {
        Button(String(localized: "Delete exercise")) { confirmingDelete = true }
            .buttonStyle(SBTextButtonStyle(color: SBColor.destructive))
            .frame(maxWidth: .infinity)
            .padding(.top, SBLayout.sectionGap)
    }

    // MARK: Sheets

    @ViewBuilder private func sheetContent(_ sheet: Sheet) -> some View {
        switch sheet {
        case .group:
            ChipListSheet(
                title: String(localized: "Muscle group"),
                options: groups.map { RadioOption(value: $0.key, title: $0.name, section: $0.region.label) },
                selection: draft.groupKey,
                onPick: { draft.groupKey = $0 },
                onDone: { self.sheet = nil }
            )
        case .kind:
            RadioListSheet(
                title: String(localized: "Equipment type"),
                options: EquipmentKind.allCases.map { RadioOption(value: $0, title: $0.label) },
                selection: draft.equipmentKind,
                onPick: { draft.equipmentKind = $0 },
                onDone: { self.sheet = nil }
            )
        case .rest:
            RadioListSheet(
                title: String(localized: "Default rest"),
                options: RestOptions.radioOptions,
                selection: draft.restSeconds ?? defaultRest,
                onPick: { draft.restSeconds = $0 },
                onDone: { self.sheet = nil }
            )
        }
    }

    // MARK: Actions

    private func cancel() {
        if hasChanges { confirmingDiscard = true } else { dismiss() }
    }

    private func save() {
        guard canSave else { return }
        let group = groups.first { $0.key == draft.groupKey }
        let target = exercise ?? Exercise(name: trimmedName, muscleGroup: group, equipmentKind: draft.equipmentKind,
                                          tracking: draft.tracking)
        target.name = trimmedName
        target.muscleGroup = group
        target.equipmentKind = draft.equipmentKind
        target.equipment = selectedEquipment
        target.tracking = draft.tracking
        target.defaultRestSeconds = draft.restSeconds
        if exercise == nil {
            context.insert(target)
            onCreate?(target)
        }
        dismiss()
    }

    private func archive() {
        exercise?.isArchived = true
        dismiss()
    }

    /// A sensible equipment type for an item picked from the gym.
    private static func kind(for category: EquipmentCategory, current: EquipmentKind) -> EquipmentKind {
        switch category {
        case .machines: [.machine, .cable].contains(current) ? current : .machine
        case .freeWeights: [.barbell, .dumbbell, .kettlebell].contains(current) ? current : .dumbbell
        case .bodyweight: .bodyweight
        case .cardio: .machine
        case .accessories: current == .band ? .band : .other
        case .benches, .other: current
        }
    }
}

#if DEBUG
#Preview("New exercise") {
    NavigationStack { ExerciseEditorScreen(exerciseID: nil) }
        .modelContainer(SampleData.previewContainer())
        .preferredColorScheme(.dark)
}

#Preview("Edit exercise") {
    let container = SampleData.previewContainer()
    let exercise = try? container.mainContext.fetch(FetchDescriptor<Exercise>()).first
    return NavigationStack { ExerciseEditorScreen(exerciseID: exercise?.persistentModelID) }
        .modelContainer(container)
        .preferredColorScheme(.dark)
}

#Preview("Edit exercise · AX5") {
    let container = SampleData.previewContainer()
    let exercise = try? container.mainContext.fetch(FetchDescriptor<Exercise>()).first
    return NavigationStack { ExerciseEditorScreen(exerciseID: exercise?.persistentModelID) }
        .modelContainer(container)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility5)
}
#endif
