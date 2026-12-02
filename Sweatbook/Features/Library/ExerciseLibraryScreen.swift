import SwiftData
import SwiftUI

/// 06 Exercise library — search and filter every exercise; open one to edit it, or + to add one.
struct ExerciseLibraryScreen: View {
    @Environment(\.navigate) private var navigate

    var body: some View {
        ExerciseBrowser(mode: .browse, title: String(localized: "Exercises")) { exercise in
            navigate(.exerciseEditor(exercise.persistentModelID))
        } newExercise: {
            navigate(.exerciseEditor(nil))
        }
    }
}

/// Picks exercises from the library to add to a workout or session (09 Build workout ›
/// Add from library), or one to plan on its own (02 Plan). Several can be picked at once.
struct ExercisePicker: View {
    var title = String(localized: "Add exercises")
    var allowsMultiple = true
    /// False when the caller has a further step (choosing a date) and closes the picker itself.
    var closesOnPick = true
    let onPick: ([Exercise]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var picked: [Exercise] = []
    @State private var creating = false
    /// An exercise created while picking just one; picked once the editor has closed.
    @State private var pendingSingle: Exercise?

    var body: some View {
        ExerciseBrowser(mode: .pick(picked.map(\.persistentModelID), multiple: allowsMultiple), title: title) { exercise in
            toggle(exercise)
        } newExercise: {
            creating = true
        }
        .safeAreaInset(edge: .bottom) {
            if allowsMultiple, !picked.isEmpty {
                Button(picked.count == 1
                       ? String(localized: "Add 1 exercise")
                       : String(localized: "Add \(picked.count) exercises")) {
                    finish(with: picked)
                }
                .buttonStyle(.sbPrimary(.large))
                .padding(.horizontal, SBLayout.sideMargin)
                .padding(.top, SBSpace.s12)
                .padding(.bottom, SBLayout.bottomPin)
                .background(SBColor.bg)
            }
        }
        .onChange(of: creating) { _, isCreating in
            guard !isCreating, let created = pendingSingle else { return }
            pendingSingle = nil
            finish(with: [created])
        }
        .navigationDestination(isPresented: $creating) {
            // A new exercise joins the picked list; the editor pops back here on Save.
            ExerciseEditorScreen(exerciseID: nil) { created in
                if allowsMultiple { picked.append(created) } else { pendingSingle = created }
            }
            .sbPushTransition()
        }
    }

    private func toggle(_ exercise: Exercise) {
        guard allowsMultiple else {
            finish(with: [exercise])
            return
        }
        if let index = picked.firstIndex(where: { $0.persistentModelID == exercise.persistentModelID }) {
            picked.remove(at: index)
        } else {
            picked.append(exercise)
        }
    }

    private func finish(with exercises: [Exercise]) {
        onPick(exercises)
        if closesOnPick { dismiss() }
    }
}

// MARK: - Browser

/// The library list shared by browsing and picking: search, muscle-group and equipment filters.
private struct ExerciseBrowser: View {
    enum Mode {
        case browse
        /// Picking; the identifiers are the exercises picked so far. With `multiple` false, a tap
        /// picks that one exercise and nothing toggles.
        case pick([PersistentIdentifier], multiple: Bool)
    }

    let mode: Mode
    let title: String
    let onSelect: (Exercise) -> Void
    let newExercise: () -> Void

    @Query(filter: #Predicate<Exercise> { !$0.isArchived }, sort: \Exercise.name) private var exercises: [Exercise]
    @Query(sort: \MuscleGroup.sortOrder) private var groups: [MuscleGroup]
    @Query private var equipment: [Equipment]

    @State private var search = ""
    @State private var groupFilter = MuscleGroupFilter()
    @State private var myGymOnly = false
    @State private var choosingGroup = false
    @ScaledMetric(relativeTo: .body) private var scaledThumbnail = SBSize.Thumbnail.row

    private var filter: EquipmentFilter { EquipmentFilter(equipment: equipment) }

    private var visible: [Exercise] {
        let query = search.trimmingCharacters(in: .whitespaces)
        return exercises.filter { exercise in
            groupFilter.includes(exercise)
                && (query.isEmpty || exercise.name.localizedStandardContains(query))
                && (!myGymOnly || filter.isAvailable(exercise))
        }
    }

    /// Group options for the sheet; `nil` is All, which clears the filter.
    private var groupOptions: [RadioOption<String?>] {
        [RadioOption(value: nil, title: String(localized: "All"))] + groups.map {
            RadioOption(value: $0.key, title: $0.name, section: $0.region.label)
        }
    }

    private var thumbnailLength: CGFloat { ExerciseThumbnail.length(scaled: scaledThumbnail) }

    private var isPicking: Bool {
        if case .pick = mode { true } else { false }
    }

    private var rowHint: String {
        switch mode {
        case .browse: String(localized: "Edits the exercise")
        case .pick(_, multiple: true): String(localized: "Adds or removes it")
        case .pick(_, multiple: false): String(localized: "Picks this exercise")
        }
    }

    var body: some View {
        SBScreen(scrolls: false) {
            SBHeader(title: title) {
                SBBackButton()
            } trailing: {
                SBIconButton(.add, label: String(localized: "New exercise"), style: .circle, action: newExercise)
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                SearchField(String(localized: "Search exercises"), text: $search)
                    .padding(.top, SBLayout.headerGap)
                filters.padding(.top, SBSpace.s12)
                Text(countLabel).sbText(.eyebrow)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, SBLayout.sectionGap)
                    .padding(.bottom, SBLayout.labelGap)
                list
            }
        }
        .sbSheet(isPresented: $choosingGroup) {
            MultiSelectChipSheet(
                title: String(localized: "Muscle group"),
                subtitle: String(localized: "Choose one or more"),
                options: groupOptions,
                isSelected: { key in key.map(groupFilter.contains) ?? groupFilter.isAll },
                onToggle: { key in
                    if let key { groupFilter.toggle(key) } else { groupFilter.clear() }
                },
                onDone: { choosingGroup = false }
            )
        }
    }

    private var countLabel: String {
        visible.count == 1 ? String(localized: "1 exercise") : String(localized: "\(visible.count) exercises")
    }

    private var filters: some View {
        SBSection {
            SBDisclosureRow(String(localized: "Muscle group"), summary: groupFilter.summary(in: groups).uppercased(), summaryIsValue: true,
                            opensSheet: true, muted: true) { choosingGroup = true }
            if filter.isActive {
                Toggle(isOn: $myGymOnly) {
                    Text("Only what my gym has").sbText(.bodyLarge, color: SBColor.textMuted)
                }
                .toggleStyle(.sb)
                .frame(minHeight: SBSize.Control.row)
            }
        }
    }

    @ViewBuilder private var list: some View {
        if visible.isEmpty {
            EmptyStateView(
                label: String(localized: "No matches"),
                message: String(localized: "Nothing in the library matches. Add it as a new exercise."),
                actionTitle: String(localized: "New exercise"),
                action: newExercise
            )
            .padding(.top, SBSpace.s16)
            Spacer()
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(visible) { exercise in
                        // Same look as `SBSection`, built by hand so the long list stays lazy.
                        ExerciseRow(exercise: exercise, isPicked: isPicked(exercise), isPicking: isPicking, hint: rowHint,
                                    thumbnailLength: thumbnailLength) {
                            onSelect(exercise)
                        }
                        .padding(.horizontal, SBLayout.groupPadding)
                        .overlay(alignment: .bottom) {
                            // Inset to the text, past the picture, as system lists do.
                            if exercise.persistentModelID != visible.last?.persistentModelID {
                                SBDivider().padding(.leading, SBLayout.groupPadding + thumbnailLength + SBLayout.iconGap)
                            }
                        }
                    }
                }
                .background(SBColor.surface, in: RoundedRectangle(cornerRadius: SBRadius.box))
                .padding(.bottom, SBLayout.sectionGap)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
        }
    }

    private func isPicked(_ exercise: Exercise) -> Bool {
        guard case .pick(let ids, _) = mode else { return false }
        return ids.contains(exercise.persistentModelID)
    }
}

/// Library row: picture, name, equipment kind, muscle group in tobacco; a check when picked.
private struct ExerciseRow: View {
    let exercise: Exercise
    let isPicked: Bool
    let isPicking: Bool
    let hint: String
    let thumbnailLength: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            SBRow(size: .large, spacing: SBSpace.s14) {
                HStack(spacing: SBLayout.iconGap) {
                    ExerciseThumbnail(exercise: exercise, length: thumbnailLength)
                    VStack(alignment: .leading, spacing: SBSpace.s4) {
                        Text(exercise.name).sbText(.bodyLarge)
                        Text(meta).sbText(.meta)
                    }
                }
            } trailing: {
                Text(exercise.muscleGroup?.name ?? "").sbText(.meta, color: SBColor.accent)
                if isPicking {
                    SBIconView(isPicked ? .done : .add, color: isPicked ? SBColor.accent : SBColor.textMuted)
                        .frame(width: SBSize.Icon.xl)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isPicked)
        .accessibilityHint(hint)
    }

    private var meta: String {
        [exercise.equipment?.name ?? exercise.equipmentKind.label, exercise.isCustom ? String(localized: "Custom") : nil]
            .compactMap(\.self)
            .joined(separator: " · ")
    }
}

#if DEBUG
#Preview("Library") {
    NavigationStack { ExerciseLibraryScreen() }
        .modelContainer(SampleData.previewContainer())
        .preferredColorScheme(.dark)
}

#Preview("Picker") {
    NavigationStack { ExercisePicker { _ in } }
        .modelContainer(SampleData.previewContainer())
        .preferredColorScheme(.dark)
}
#endif
