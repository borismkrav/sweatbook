import SwiftData
import SwiftUI

/// The targets of one exercise in a workout: how many sets, reps, weight (or time / distance) and
/// rest, the note, and each set on its own for drops, pyramids, warm-ups and AMRAP sets. The rows
/// at the top change every set at once and keep the shape of sets that differ (a pyramid stepped
/// up stays a pyramid); tapping a set edits it alone. Typing a value swaps the sheet to the number
/// pad and back, so typed targets join the unsaved ones.
struct EntryTargetsSheet: View {
    let exercise: Exercise?
    let unit: WeightUnit
    let defaultRest: Int
    let onSave: (WorkoutDraft.Entry) -> Void
    let onCancel: () -> Void

    @State private var entry: WorkoutDraft.Entry
    @State private var page: Page = .all
    @State private var typing: Field?

    init(entry: WorkoutDraft.Entry, exercise: Exercise?, unit: WeightUnit, defaultRest: Int,
         onSave: @escaping (WorkoutDraft.Entry) -> Void, onCancel: @escaping () -> Void) {
        self.exercise = exercise
        self.unit = unit
        self.defaultRest = defaultRest
        self.onSave = onSave
        self.onCancel = onCancel
        _entry = State(initialValue: entry)
    }

    /// Every set at once, or one set.
    private enum Page: Hashable { case all, set(Int) }

    /// A value being typed.
    private enum Field { case sets, reps, repsUpTo, weight, time, distance, rest }

    private var tracking: TrackingType { exercise?.tracking ?? .weightReps }
    /// The rest between sets: the workout's for this exercise, else the exercise's own, else the default.
    private var exerciseRest: Int { entry.restSeconds ?? exercise?.defaultRestSeconds ?? defaultRest }

    var body: some View {
        if let typing {
            NumberEntrySheet(entry: numberEntry(for: typing), eyebrow: eyebrow, value: value(of: typing)) { typed in
                set(typing, to: typed)
                self.typing = nil
            } onCancel: {
                self.typing = nil
            }
        } else if case .set(let index) = page, entry.sets.indices.contains(index) {
            setPage(index)
        } else {
            allSets
        }
    }

    /// The number pad's eyebrow: the exercise, and the set when one is being edited.
    private var eyebrow: String {
        let name = exercise?.name ?? ""
        guard case .set(let index) = page else { return name }
        return String(localized: "\(name) · Set \(index + 1)")
    }

    // MARK: Every set

    private var allSets: some View {
        VStack(alignment: .leading, spacing: 0) {
            SBSheetHeader(title: exercise?.name ?? "", eyebrow: String(localized: "Targets"),
                          actionTitle: String(localized: "Cancel"), action: onCancel)
            VStack(spacing: 0) {
                SBStepperRow(title: String(localized: "Sets"), value: entry.sets.count.formatted(),
                             decrement: { if entry.sets.count > 1 { entry.sets.removeLast() } },
                             increment: { if entry.sets.count < SetPlan.maxSets, let last = entry.sets.last { entry.sets.append(last) } },
                             edit: { typing = .sets })
                switch tracking {
                case .weightReps:
                    allRepsRow
                    SBStepperRow(title: String(localized: "Weight (\(unit.symbol))"), value: SetPlan.load(entry.sets, unit: unit) ?? "—",
                                 decrement: { shiftWeights(-1) }, increment: { shiftWeights(1) }, edit: { typing = .weight })
                case .repsOnly:
                    allRepsRow
                case .time:
                    SBStepperRow(title: String(localized: "Time"), value: SetPlan.time(entry.sets),
                                 decrement: { shiftSeconds(-5) }, increment: { shiftSeconds(5) }, edit: { typing = .time })
                case .distance:
                    SBStepperRow(title: String(localized: "Distance (\(unit.distanceSymbol))"),
                                 value: SetPlan.distance(entry.sets, unit: unit),
                                 decrement: { shiftDistance(-1) }, increment: { shiftDistance(1) }, edit: { typing = .distance })
                }
                SBStepperRow(title: String(localized: "Rest"), value: Format.rest(seconds: exerciseRest).uppercased(),
                             decrement: { entry.restSeconds = max(0, exerciseRest - SessionProgress.restStep) },
                             increment: { entry.restSeconds = min(SessionProgress.restRange.upperBound, exerciseRest + SessionProgress.restStep) },
                             edit: { typing = .rest })
            }
            .sbRuleAbove()
            .padding(.top, SBSpace.s16)

            SBSection(title: String(localized: "Each set")) {
                // A set is its place in the order: removing set 2 makes set 3 the new set 2.
                ForEach(Array(entry.sets.enumerated()), id: \.offset) { index, set in
                    setRow(set, index: index)
                }
            }
            .padding(.top, SBLayout.sectionGap)

            SBTextField(String(localized: "Note: tempo, effort, cues"), text: $entry.note, filled: true)
                .accessibilityLabel(String(localized: "Note"))
                .padding(.top, SBLayout.sectionGap)

            Button(String(localized: "Save targets")) { onSave(entry) }
                .buttonStyle(.sbPrimary(.compact))
                .padding(.top, SBSpace.s24)
        }
    }

    private var allRepsRow: some View {
        SBStepperRow(title: String(localized: "Reps"), value: SetPlan.reps(entry.sets),
                     decrement: { shiftReps(-1) }, increment: { shiftReps(1) }, edit: { typing = .reps })
    }

    /// "1 · Warm-up · 40 × 10", opening that set.
    private func setRow(_ set: SetTarget, index: Int) -> some View {
        Button { page = .set(index) } label: {
            SBRow {
                Text("\(index + 1)").sbText(.value)
                    .frame(width: SBSize.Icon.tall, alignment: .leading)
                VStack(alignment: .leading, spacing: SBSpace.s4) {
                    Text(set.valueText(tracking: tracking, unit: unit)).sbText(.body)
                    if let tag = set.tag { Text(tag).sbText(.meta) }
                }
            } trailing: {
                SBIconView(.chevronRight, color: SBColor.textMuted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "Set \(index + 1)"))
        .accessibilityValue([set.tag, set.valueText(tracking: tracking, unit: unit)].compactMap(\.self).joined(separator: ", "))
        .accessibilityHint(String(localized: "Edits this set"))
    }

    // MARK: One set

    private func setPage(_ index: Int) -> some View {
        let set = entry.sets[index]
        return VStack(alignment: .leading, spacing: 0) {
            SBSheetHeader(title: String(localized: "Set \(index + 1)"), eyebrow: exercise?.name,
                          actionTitle: String(localized: "Done"), action: { page = .all })

            Text("Type").sbText(.eyebrow).accessibilityAddTraits(.isHeader)
                .padding(.top, SBSpace.s16)
            // A drop follows another set, so the first set can't be one.
            SBChipGroup {
                ForEach(SetTarget.Kind.allCases.filter { index > 0 || $0 != .drop }, id: \.self) { kind in
                    SBChip(kind.label, isSelected: set.kind == kind) { entry.sets[index].kind = kind }
                }
            }
            .padding(.top, SBSpace.s6)

            VStack(spacing: 0) {
                switch tracking {
                case .weightReps:
                    repsRows(index)
                    SBStepperRow(title: String(localized: "Weight (\(unit.symbol))"),
                                 value: set.weightKilograms.map { Format.weightNumber(kilograms: $0, unit: unit) } ?? "—",
                                 decrement: { stepWeight(of: index, by: -1) }, increment: { stepWeight(of: index, by: 1) },
                                 edit: { typing = .weight })
                case .repsOnly:
                    repsRows(index)
                case .time:
                    SBStepperRow(title: String(localized: "Time"), value: Format.clock(seconds: set.seconds ?? 0),
                                 decrement: { entry.sets[index].seconds = max(5, (set.seconds ?? 30) - 5) },
                                 increment: { entry.sets[index].seconds = (set.seconds ?? 30) + 5 },
                                 edit: { typing = .time })
                case .distance:
                    SBStepperRow(title: String(localized: "Distance (\(unit.distanceSymbol))"),
                                 value: Format.distance(meters: set.meters ?? 0, unit: unit),
                                 decrement: { stepDistance(of: index, by: -1) }, increment: { stepDistance(of: index, by: 1) },
                                 edit: { typing = .distance })
                }
                SBStepperRow(title: String(localized: "Rest after"), value: Format.rest(seconds: restAfter(index)).uppercased(),
                             decrement: { setRest(after: index, to: restAfter(index) - SessionProgress.restStep) },
                             increment: { setRest(after: index, to: restAfter(index) + SessionProgress.restStep) },
                             edit: { typing = .rest })
            }
            .sbRuleAbove()
            .padding(.top, SBSpace.s16)

            SBTextField(String(localized: "Note: RPE 9, top set"), text: $entry.sets[index].note, filled: true)
                .accessibilityLabel(String(localized: "Set note"))
                .padding(.top, SBLayout.sectionGap)

            if entry.sets.count > 1 {
                Button(String(localized: "Remove set"), role: .destructive) { removeSet(index) }
                    .buttonStyle(SBTextButtonStyle(color: SBColor.destructive))
                    .frame(maxWidth: .infinity)
                    .padding(.top, SBSpace.s16)
            }
        }
    }

    @ViewBuilder private func repsRows(_ index: Int) -> some View {
        let set = entry.sets[index]
        SBStepperRow(title: set.kind == .amrap ? String(localized: "Reps to beat") : String(localized: "Reps"),
                     value: set.reps.map { $0.formatted() } ?? "—",
                     decrement: { entry.sets[index].reps = Self.clampedReps((set.reps ?? 10) - 1) },
                     increment: { entry.sets[index].reps = Self.clampedReps((set.reps ?? 9) + 1) },
                     edit: { typing = .reps })
        // An AMRAP set has no top; any other set can aim for a range.
        if set.kind != .amrap {
            SBStepperRow(title: String(localized: "Up to"), value: set.repsUpTo.map { $0.formatted() } ?? "—",
                         decrement: { stepRepsUpTo(of: index, by: -1) }, increment: { stepRepsUpTo(of: index, by: 1) },
                         edit: { typing = .repsUpTo })
        }
    }

    /// The rest after set `index`: its own, else none before a drop, else the exercise's.
    private func restAfter(_ index: Int) -> Int {
        SetPlan.plannedRest(after: index, in: entry.sets) ?? exerciseRest
    }

    /// Stores a set's own rest only when it differs from what it would get anyway, so a set
    /// stepped back to the usual rest follows the exercise's rest again.
    private func setRest(after index: Int, to seconds: Int) {
        let clamped = min(SessionProgress.restRange.upperBound, max(SessionProgress.restRange.lowerBound, seconds))
        entry.sets[index].restSeconds = nil
        if clamped != restAfter(index) { entry.sets[index].restSeconds = clamped }
    }

    private func removeSet(_ index: Int) {
        entry.sets.remove(at: index)
        // The new first set can't be a drop.
        if entry.sets.first?.kind == .drop { entry.sets[0].kind = .working }
        page = .all
    }

    // MARK: Stepping

    /// Moves every set's reps (and rep range) by `change`, keeping their shape.
    private func shiftReps(_ change: Int) {
        for index in entry.sets.indices {
            let reps = entry.sets[index].reps ?? (entry.sets[index].kind == .amrap ? nil : 10)
            entry.sets[index].reps = reps.map { Self.clampedReps($0 + change) }
            entry.sets[index].repsUpTo = entry.sets[index].repsUpTo.map { Self.clampedReps($0 + change) }
        }
    }

    private func shiftWeights(_ steps: Double) {
        for index in entry.sets.indices { stepWeight(of: index, by: steps) }
    }

    private func shiftSeconds(_ change: Int) {
        for index in entry.sets.indices { entry.sets[index].seconds = max(5, (entry.sets[index].seconds ?? 30) + change) }
    }

    private func shiftDistance(_ steps: Double) {
        for index in entry.sets.indices { stepDistance(of: index, by: steps) }
    }

    /// No weight reads as "—" (bodyweight or not yet known), as stepping down to zero does.
    private func stepWeight(of index: Int, by steps: Double) {
        let current = entry.sets[index].weightKilograms.map { unit.displayWeight(fromKilograms: $0) } ?? 0
        let next = max(0, current + steps * unit.weightStep)
        entry.sets[index].weightKilograms = next == 0 ? nil : unit.kilograms(fromDisplay: next)
    }

    private func stepDistance(of index: Int, by steps: Double) {
        let current = entry.sets[index].meters.map { unit.displayDistance(fromMeters: $0) } ?? 0
        entry.sets[index].meters = unit.meters(fromDisplay: max(unit.distanceStep, current + steps * unit.distanceStep))
    }

    /// The top of the range steps up from the reps; stepping it down to the reps ends the range.
    private func stepRepsUpTo(of index: Int, by change: Int) {
        let reps = entry.sets[index].reps ?? 0
        let next = (entry.sets[index].repsUpTo ?? reps) + change
        entry.sets[index].repsUpTo = next > reps ? Self.clampedReps(next) : nil
    }

    private static func clampedReps(_ value: Int) -> Int {
        min(Int(NumberEntry.reps.range.upperBound), max(Int(NumberEntry.reps.range.lowerBound), value))
    }

    // MARK: Typing

    /// The set being edited, or nil when the value applies to every set.
    private var editedSet: Int? {
        if case .set(let index) = page { index } else { nil }
    }

    private func numberEntry(for field: Field) -> NumberEntry {
        switch field {
        case .sets: .sets
        case .reps: .reps
        case .repsUpTo: .repsUpTo
        case .weight: .weight(unit: unit)
        case .time: .time
        case .distance: .distance(unit: unit)
        case .rest: .rest
        }
    }

    /// The value in display units, as the field starts out: the edited set's, else the first set's.
    private func value(of field: Field) -> Double {
        let set = entry.sets[editedSet ?? 0]
        return switch field {
        case .sets: Double(entry.sets.count)
        case .reps: Double(set.reps ?? 0)
        case .repsUpTo: Double(set.repsUpTo ?? (set.reps ?? 0) + 1)
        case .weight: set.weightKilograms.map { unit.displayWeight(fromKilograms: $0) } ?? 0
        case .time: Double(set.seconds ?? 0)
        case .distance: set.meters.map { unit.displayDistance(fromMeters: $0) } ?? 0
        case .rest: Double(editedSet.map(restAfter) ?? exerciseRest)
        }
    }

    /// Writes a typed value into the edited set, or into every set.
    private func set(_ field: Field, to value: Double) {
        if field == .sets {
            let count = Int(value)
            while entry.sets.count > count { entry.sets.removeLast() }
            while entry.sets.count < count, let last = entry.sets.last { entry.sets.append(last) }
            return
        }
        if field == .rest {
            if let editedSet { setRest(after: editedSet, to: Int(value)) } else { entry.restSeconds = Int(value) }
            return
        }
        let indices = editedSet.map { [$0] } ?? Array(entry.sets.indices)
        for index in indices {
            switch field {
            case .reps:
                entry.sets[index].reps = Int(value)
                if let high = entry.sets[index].repsUpTo, high <= Int(value) { entry.sets[index].repsUpTo = nil }
            case .repsUpTo:
                entry.sets[index].repsUpTo = Int(value) > (entry.sets[index].reps ?? 0) ? Int(value) : nil
            case .weight: entry.sets[index].weightKilograms = value == 0 ? nil : unit.kilograms(fromDisplay: value)
            case .time: entry.sets[index].seconds = Int(value)
            case .distance: entry.sets[index].meters = unit.meters(fromDisplay: value)
            case .sets, .rest: break
            }
        }
    }
}
