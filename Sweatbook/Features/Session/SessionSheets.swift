import SwiftData
import SwiftUI

// MARK: - Sheets

/// Every exercise of the session. Tapping one goes to it; while live, long press and drag
/// reorders them (the system's reorder, as in Build workout), and VoiceOver gets Move up / Move
/// down actions. A finished session keeps its order.
struct SessionListSheet: View {
    let entries: [WorkoutExercise]
    let index: Int
    let session: WorkoutSession
    let state: SessionState
    let unit: WeightUnit
    let onPick: (Int) -> Void
    /// Nil when reviewing a finished session, which takes no new exercises.
    let onAdd: (() -> Void)?
    /// Moves exercises before another (nil = the end); nil when reviewing a finished session.
    let onMove: (([PersistentIdentifier], PersistentIdentifier?) -> Void)?
    let onClose: () -> Void

    private var groupKeys: [String?] { entries.map(\.groupKey) }
    private var order: [PersistentIdentifier] { entries.map(\.persistentModelID) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("This session").sbText(.title).accessibilityAddTraits(.isHeader)
                Spacer()
                SBIconButton(.close, label: String(localized: "Close"), alignment: .trailing, action: onClose)
            }
            VStack(spacing: 0) {
                ForEach(entries, id: \.persistentModelID) { entry in
                    row(entry, position: order.firstIndex(of: entry.persistentModelID) ?? 0)
                }
                .reorderable()
            }
            .reorderContainer(for: WorkoutExercise.self, itemID: \.persistentModelID, isEnabled: onMove != nil) { difference in
                let destination: PersistentIdentifier? = switch difference.destination.position {
                case .before(let id): id
                case .end: nil
                }
                onMove?(difference.sources, destination)
            }
            .sensoryFeedback(.selection, trigger: order)
            .sbRuleAbove()
            .padding(.top, SBSpace.s10)
            if let onAdd {
                Button(String(localized: "Add exercise"), action: onAdd)
                    .buttonStyle(.sbDashed)
                    .padding(.top, SBSpace.s14)
            }
        }
    }

    private func row(_ entry: WorkoutExercise, position: Int) -> some View {
        let complete = SessionProgress.isComplete(entry, in: session, state: state)
        let isCurrent = position == index && !complete
        let logged = SessionProgress.sets(of: entry, in: session).count
        let planned = SessionProgress.plannedSets(of: entry, state: state)
        let partner = ExerciseGroups.partner(of: position, in: groupKeys).map { entries[$0].name }
        let circuit = ExerciseGroups.run(containing: position, in: groupKeys).flatMap { ExerciseGroups.isCircuit($0) ? $0 : nil }
        let status = complete ? String(localized: "Done")
            : isCurrent ? String(localized: "Now")
            : logged > 0 ? "\(logged) / \(planned)" : ""
        return Button { onPick(position) } label: {
            HStack(spacing: SBSpace.s14) {
                Group {
                    if complete {
                        SBIconView(.done, color: SBColor.textMuted)
                    } else {
                        Text(String(format: "%02d", position + 1)).sbText(.value, color: isCurrent ? SBColor.accent : SBColor.textMuted)
                    }
                }
                .frame(width: SBSize.Icon.xl + SBSpace.s4, alignment: .leading)
                ExerciseThumbnail(exercise: entry.exercise)
                VStack(alignment: .leading, spacing: SBSpace.s4) {
                    Text(entry.name).sbText(isCurrent ? .itemTitleStrong : .itemTitle, color: complete ? SBColor.textMuted : SBColor.text)
                    HStack(spacing: SBLayout.iconGapCompact) {
                        if partner != nil { SBIconView(.link, size: SBSize.Icon.s, color: SBColor.accent) }
                        if circuit != nil { SBIconView(.circuit, size: SBSize.Icon.s, color: SBColor.accent) }
                        Text(entry.targetLabel(unit: unit)).sbText(.meta)
                    }
                }
                Spacer(minLength: 0)
                Text(status).sbText(.meta, color: isCurrent ? SBColor.accent : SBColor.textMuted)
            }
            .frame(minHeight: SBSize.Control.rowLarge)
            .background(SBColor.surface)
            .contentShape(Rectangle())
            .contentShape(.dragPreview, RoundedRectangle(cornerRadius: SBRadius.box))
        }
        .buttonStyle(SBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityActions {
            if let onMove {
                if position > 0 {
                    Button(String(localized: "Move up")) { onMove([entry.persistentModelID], order[position - 1]) }
                }
                if position < entries.count - 1 {
                    Button(String(localized: "Move down")) {
                        onMove([entry.persistentModelID], position + 2 < entries.count ? order[position + 2] : nil)
                    }
                }
            }
        }
        .accessibilityValue(partner.map { String(localized: "Superset with \($0)") }
            ?? circuit.map { String(localized: "Circuit, \(position - $0.lowerBound + 1) of \($0.count)") } ?? "")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

struct AddExerciseSheet: View {
    let current: WorkoutExercise?
    let existing: [WorkoutExercise]
    let onPick: (Exercise) -> Void
    let onBack: () -> Void

    @Query(filter: #Predicate<Exercise> { !$0.isArchived }, sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""

    private var results: [Exercise] {
        let used = Set(existing.compactMap { $0.exercise?.persistentModelID })
        let query = search.trimmingCharacters(in: .whitespaces)
        let available = exercises.filter { !used.contains($0.persistentModelID) }
        if query.isEmpty {
            let group = current?.exercise?.muscleGroup?.key
            return Array(available.filter { $0.muscleGroup?.key == group }.prefix(12))
        }
        return Array(available.filter { $0.name.localizedStandardContains(query) }.prefix(30))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Add exercise").sbText(.title).accessibilityAddTraits(.isHeader)
            HStack(spacing: SBLayout.iconGap) {
                SBIconView(.search, size: SBSize.Icon.m, color: SBColor.textMuted)
                TextField("", text: $search, prompt: Text("Search your library").foregroundStyle(SBColor.textMuted))
                    .sbText(.body)
                    .tint(SBColor.accent)
                    .autocorrectionDisabled()
                    .accessibilityLabel(String(localized: "Search library"))
            }
            .padding(.horizontal, SBLayout.fieldPadding)
            .frame(minHeight: SBSize.Control.row)
            .background(SBColor.bg, in: RoundedRectangle(cornerRadius: SBRadius.box))
            .overlay { RoundedRectangle(cornerRadius: SBRadius.box).strokeBorder(SBColor.line, lineWidth: SBStroke.hairline) }
            .padding(.top, SBSpace.s10)

            Text(search.isEmpty
                 ? String(localized: "Suggested · \(current?.exercise?.muscleGroup?.name ?? "")")
                 : String(localized: "Results"))
                .sbText(.eyebrow)
                .padding(.top, SBSpace.s18)
                .padding(.bottom, SBSpace.s6)

            VStack(spacing: 0) {
                ForEach(results) { exercise in
                    Button { onPick(exercise) } label: {
                        HStack(spacing: SBSpace.s14) {
                            ExerciseThumbnail(exercise: exercise)
                            VStack(alignment: .leading, spacing: SBSpace.s4) {
                                Text(exercise.name).sbText(.bodyLarge)
                                Text("\(exercise.equipmentKind.label) · \(exercise.muscleGroup?.name ?? "")").sbText(.meta)
                            }
                            Spacer(minLength: 0)
                            SBIconView(.add, size: SBSize.Icon.s, color: SBColor.accent)
                                .frame(width: SBSize.Circle.dictation, height: SBSize.Circle.dictation)
                                .overlay { Circle().strokeBorder(SBColor.accent, lineWidth: SBStroke.hairline) }
                        }
                        .frame(minHeight: SBSize.Control.rowLarge)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SBPressStyle())
                    .accessibilityLabel(String(localized: "Add \(exercise.name)"))
                }
            }
            .sbRuleAbove()

            Button(String(localized: "Back to session list"), action: onBack)
                .buttonStyle(.sbSecondary(.compact))
                .padding(.top, SBSpace.s14)
        }
    }
}

struct EditSetSheet: View {
    @Bindable var set: LoggedSet
    let unit: WeightUnit
    /// A single cardio effort: kept as one set, but shown as its result, with its time.
    let isEffort: Bool
    /// Typing one of the set's numbers instead of stepping to it.
    let onType: (SetMetric) -> Void
    let onDone: () -> Void

    @Environment(\.modelContext) private var context

    var body: some View {
        let tracking = set.entry?.tracking ?? .weightReps
        VStack(alignment: .leading, spacing: 0) {
            SBSheetHeader(title: isEffort ? String(localized: "Result") : String(localized: "Set \(set.index + 1)"), eyebrow: set.entry?.name,
                          actionTitle: String(localized: "Done"), action: onDone)
            VStack(spacing: 0) {
                if tracking == .weightReps {
                    SBStepperRow(title: String(localized: "Weight (\(unit.symbol))"),
                                 value: Format.weightNumber(kilograms: set.weightKilograms ?? 0, unit: unit)) {
                        set.weightKilograms = max(0, unit.kilograms(fromDisplay: unit.displayWeight(fromKilograms: set.weightKilograms ?? 0) - unit.weightStep))
                    } increment: {
                        set.weightKilograms = unit.kilograms(fromDisplay: unit.displayWeight(fromKilograms: set.weightKilograms ?? 0) + unit.weightStep)
                    } edit: {
                        onType(.weight)
                    }
                }
                if tracking == .weightReps || tracking == .repsOnly {
                    SBStepperRow(title: String(localized: "Reps"), value: "\(set.reps ?? 0)") {
                        set.reps = max(0, (set.reps ?? 0) - 1)
                    } increment: {
                        set.reps = (set.reps ?? 0) + 1
                    } edit: {
                        onType(.reps)
                    }
                }
                if tracking == .time || isEffort {
                    SBStepperRow(title: String(localized: "Time"), value: Format.stopwatch(seconds: set.seconds ?? 0)) {
                        set.seconds = max(0, (set.seconds ?? 0) - 5)
                    } increment: {
                        set.seconds = (set.seconds ?? 0) + 5
                    } edit: {
                        onType(.time)
                    }
                }
                if tracking == .distance {
                    SBStepperRow(title: String(localized: "Distance"), value: Format.distance(meters: set.meters ?? 0, unit: unit)) {
                        set.meters = max(0, unit.meters(fromDisplay: unit.displayDistance(fromMeters: set.meters ?? 0) - unit.distanceStep))
                    } increment: {
                        set.meters = unit.meters(fromDisplay: unit.displayDistance(fromMeters: set.meters ?? 0) + unit.distanceStep)
                    } edit: {
                        onType(.distance)
                    }
                }
            }
            .sbRuleAbove()
            .padding(.top, SBSpace.s16)

            Button(isEffort ? String(localized: "Delete result") : String(localized: "Delete set"), role: .destructive) {
                SessionActions.deleteSet(set, in: context)
                onDone()
            }
            .buttonStyle(SBTextButtonStyle(color: SBColor.destructive))
            .frame(maxWidth: .infinity)
            .padding(.top, SBSpace.s16)
        }
    }

}
