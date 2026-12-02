import SwiftData
import SwiftUI

/// 09 Build workout — tell Coach what you want and it fills in the form, or fill it in by hand.
/// Edits a draft. The form ends in one primary button: Plan it saves the workout onto the chosen
/// day; an existing workout with no day chosen gets Save instead, which returns to the previous screen.
struct WorkoutBuilderScreen: View {
    let route: WorkoutBuilderRoute

    @Environment(\.modelContext) private var context

    var body: some View {
        let workout = route.workoutID.flatMap { context.model(for: $0) as? Workout }
        WorkoutBuilderForm(workout: workout, plannedDate: route.plannedDate)
    }
}

private struct WorkoutBuilderForm: View {
    let workout: Workout?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.showInPlan) private var showInPlan
    @Environment(\.modelContext) private var context
    @Environment(CoachService.self) private var coach
    @Query private var profiles: [UserProfile]

    @State private var draft: WorkoutDraft
    @State private var original: WorkoutDraft
    @State private var brief = ""
    @State private var coachModel: CoachConversationModel?
    /// The name Coach last filled in, so a redraft can replace it unless the user has since typed their own.
    @State private var coachName: String?
    @State private var editingEntry: WorkoutDraft.Entry?
    @State private var addingExercises = false
    @State private var pickingDate = false
    @State private var confirmingDiscard = false
    @State private var confirmingDelete = false
    /// The upper row of two being linked when each is already in a group, so the screen asks
    /// whether to pair them or join everything into a circuit.
    @State private var choosingLink: Int?
    @State private var deletingOnDisappear = false
    @State private var dictation = Dictation()
    @FocusState private var isBriefFocused: Bool

    init(workout: Workout?, plannedDate: Date?) {
        self.workout = workout
        // One copy for both, so entry IDs match and an untouched form compares equal. The
        // planner's day starts chosen and isn't a change: Cancel on an untouched form just leaves.
        var base = workout.map { WorkoutDraft($0) } ?? WorkoutDraft()
        base.chosenDate = plannedDate.map { Calendar.current.startOfDay(for: $0) }
        _draft = State(initialValue: base)
        _original = State(initialValue: base)
    }

    private var unit: WeightUnit { profiles.first?.unit ?? .pounds }
    private var defaultRest: Int { profiles.first?.defaultRestSeconds ?? 120 }
    private var hasChanges: Bool { draft != original }
    private var canSave: Bool { draft.isComplete }

    private var calendar: Calendar { UserProfile.calendar(for: profiles.first) }

    var body: some View {
        SBScreen {
            SBHeader(workout == nil ? String(localized: "New workout") : String(localized: "Edit workout")) {
                Button(String(localized: "Cancel"), action: cancel)
                    .buttonStyle(SBTextButtonStyle(color: SBColor.textMuted))
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                if workout == nil {
                    coachBrief.padding(.top, SBSpace.s24)
                    manualDivider.padding(.top, SBLayout.sectionGapLarge)
                }
                nameField.padding(.top, workout == nil ? SBLayout.sectionGap : SBSpace.s24)
                typePicker.padding(.top, SBLayout.sectionGap)
                exerciseList.padding(.top, SBLayout.sectionGapLarge)
                schedule.padding(.top, SBLayout.sectionGapLarge)
                planButton.padding(.top, SBLayout.sectionGapLarge)
                if workout != nil {
                    Button(String(localized: "Delete workout")) { confirmingDelete = true }
                        .buttonStyle(SBTextButtonStyle(color: SBColor.destructive))
                        .frame(maxWidth: .infinity)
                        .padding(.top, SBLayout.sectionGap)
                }
            }
        }
        .swipeBackLocked(hasChanges)
        .navigationDestination(isPresented: $addingExercises) {
            ExercisePicker { exercises in
                draft.entries += exercises.map { WorkoutDraft.entry(for: $0) }
            }
            .sbPushTransition()
        }
        .sbSheet(item: $editingEntry) { entry in
            EntryTargetsSheet(
                entry: entry,
                exercise: context.model(for: entry.exerciseID) as? Exercise,
                unit: unit,
                defaultRest: defaultRest,
                onSave: { updated in
                    if let index = draft.entries.firstIndex(where: { $0.id == updated.id }) { draft.entries[index] = updated }
                    editingEntry = nil
                },
                onCancel: { editingEntry = nil }
            )
        }
        .sbSheet(isPresented: $pickingDate) {
            ChooseDateSheet(chosen: draft.chosenDate, calendar: calendar) { date in
                draft.chosenDate = date
                pickingDate = false
            } onCancel: { pickingDate = false }
        }
        .confirmationDialog(String(localized: "Discard this workout?"), isPresented: $confirmingDiscard,
                            titleVisibility: .visible) {
            Button(String(localized: "Discard changes"), role: .destructive) { dismiss() }
            Button(String(localized: "Keep editing"), role: .cancel) {}
        }
        .confirmationDialog(String(localized: "Delete \(draft.trimmedName)?"), isPresented: $confirmingDelete,
                            titleVisibility: .visible) {
            if historyCount == 0 {
                Button(String(localized: "Delete workout"), role: .destructive) { deletePermanently() }
            } else {
                Button(String(localized: "Delete, keep history"), role: .destructive) { archive() }
                if !isInProgress {
                    Button(String(localized: "Delete workout and history"), role: .destructive) { deletePermanently() }
                }
            }
        } message: {
            if historyCount == 0 {
                Text("It leaves your workouts and plan.")
            } else if isInProgress {
                Text("It leaves your workouts and plan. Finish the session in progress to delete its history too.")
            } else {
                Text("Keep history to leave the sessions you’ve done in your history and stats. Deleting history too erases ^[\(historyCount) session](inflect: true) for good.")
            }
        }
        .confirmationDialog(String(localized: "Link these exercises?"), isPresented: isChoosingLink,
                            titleVisibility: .visible, presenting: choosingLink) { index in
            Button(String(localized: "Create superset")) { regroup { $0.link(index, as: .superset) } }
            Button(String(localized: "Link all into circuit")) { regroup { $0.link(index, as: .circuit) } }
            Button(String(localized: "Cancel"), role: .cancel) {}
        } message: { index in
            Text("\(exerciseName(at: index)) and \(exerciseName(at: index + 1)) are each linked already. Pair just these two, or link everything into one circuit?")
        }
        .onDisappear {
            if deletingOnDisappear, let workout { SessionActions.deletePermanently(workout, in: context) }
        }
        .onChange(of: dictation.text) { _, text in
            if dictation.isListening { brief = text }
        }
        .onChange(of: coachModel?.status) { _, status in
            if status == .idle, let proposal = coachModel?.latestProposal { apply(proposal) }
        }
    }

    // MARK: Name

    private var nameField: some View {
        VStack(alignment: .leading, spacing: SBSpace.s6) {
            Text("Name").sbText(.eyebrow)
            TextField("", text: $draft.name, prompt: Text("Workout name").foregroundStyle(SBColor.textMuted))
                .sbText(.heading)
                .tint(SBColor.accent)
                .frame(minHeight: SBSize.Control.field)
                .overlay(alignment: .bottom) { Rectangle().fill(SBColor.accent).frame(height: SBStroke.hairline) }
                .submitLabel(.done)
                .accessibilityLabel(String(localized: "Workout name"))
        }
    }

    // MARK: Coach

    private var coachBrief: some View {
        VStack(alignment: .leading, spacing: SBSpace.s10) {
            SBCoachLabel(String(localized: "Tell Coach what you want"))
            Text("Coach fills in the name, type and exercises below. You can edit anything before you save.")
                .sbText(.bodySmall)
            SBTextArea(placeholder: String(localized: "e.g. Upper push, 45 min, heavy compound first"),
                       text: $brief, size: .compact, isListening: dictation.isListening,
                       submit: .init(label: coachButtonTitle, isEnabled: canDraft, isWorking: isDrafting) {
                           Task { await draftWithCoach() }
                       }) {
                Task { await dictation.toggle(appendingTo: brief) }
            }
            .background(SBColor.surface, in: RoundedRectangle(cornerRadius: SBRadius.box))
            .focused($isBriefFocused)
            .sensoryFeedback(.success, trigger: draft.entries.count) { old, new in old == 0 && new > 0 && coachModel != nil }

            if case .failed(let message, let recovery) = coachModel?.status {
                VStack(alignment: .leading, spacing: SBSpace.s4) {
                    Text(message).sbText(.body)
                    if let recovery { Text(recovery).sbText(.bodySmall) }
                }
            }
        }
    }

    /// Splits the Coach prompt from the hand-built form, which Coach's draft fills in.
    private var manualDivider: some View {
        HStack(spacing: SBSpace.s12) {
            SBDivider()
            Text("Or enter manually").sbText(.eyebrow)
                .multilineTextAlignment(.center)
                .layoutPriority(1)
                .accessibilityAddTraits(.isHeader)
            SBDivider()
        }
    }

    private var isDrafting: Bool { coachModel?.status == .working }
    private var canDraft: Bool { !isDrafting && !brief.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// The submit arrow's VoiceOver label.
    private var coachButtonTitle: String {
        if isDrafting { return String(localized: "Drafting…") }
        return coachModel?.latestProposal == nil ? String(localized: "Draft with Coach") : String(localized: "Draft again")
    }

    /// Drops the keyboard first so the form Coach fills in below is in view.
    private func draftWithCoach() async {
        isBriefFocused = false
        await dictation.stop()
        let model = coachModel ?? CoachConversationModel.start(
            kind: .workout, title: brief.trimmingCharacters(in: .whitespacesAndNewlines), context: context, coach: coach
        )
        coachModel = model
        let ask = model.latestProposal == nil
            ? brief
            : String(localized: "Draft a different version. \(brief)")
        await model.send(ask)
    }

    private func apply(_ proposal: WorkoutProposal) {
        if draft.trimmedName.isEmpty || draft.name == original.name || draft.name == coachName {
            draft.name = proposal.name
            coachName = proposal.name
        }
        draft.type = proposal.type
        draft.entries = proposal.entries(in: context).compactMap { WorkoutDraft.entry(copying: $0) }
    }

    // MARK: Type

    private var typePicker: some View {
        VStack(alignment: .leading, spacing: SBSpace.s10) {
            Text("Type").sbText(.eyebrow).accessibilityAddTraits(.isHeader)
            HStack(spacing: SBLayout.chipGap) {
                ForEach(WorkoutType.allCases, id: \.self) { type in
                    let isOn = type == draft.type
                    Button { draft.type = type } label: {
                        VStack(spacing: SBSpace.s8) {
                            SBTypeMark(kind: type.mark, size: SBSize.Mark.m)
                            Text(type.label).sbText(.buttonSmall, color: isOn ? SBColor.text : SBColor.textMuted)
                        }
                        .frame(maxWidth: .infinity, minHeight: SBSize.Control.field)
                        .background { RoundedRectangle(cornerRadius: SBRadius.box).fill(isOn ? SBColor.surface : .clear) }
                        .overlay {
                            RoundedRectangle(cornerRadius: SBRadius.box)
                                .strokeBorder(isOn ? SBColor.accent : SBColor.line, lineWidth: SBStroke.hairline)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SBPressStyle(scales: true))
                    .animation(SBMotion.standard, value: isOn)
                    .sensoryFeedback(.selection, trigger: isOn) { _, selected in selected }
                    .accessibilityLabel(type.label)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
    }

    // MARK: Exercises

    /// Long press and drag reorders the rows (the system's reorder, so it lifts, scrolls and drops
    /// like any iOS list). The link control on each boundary joins two rows into a superset, or
    /// three or more into a circuit; rows
    /// have no context menu, so a long press always starts a drag. VoiceOver gets the same
    /// moves and links as actions.
    private var exerciseList: some View {
        VStack(alignment: .leading, spacing: SBSpace.s10) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: SBLayout.iconGap) {
                    SBEyebrow(coachModel?.latestProposal != nil
                              ? String(localized: "Drafted by Coach") : String(localized: "Exercises"))
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    if !draft.entries.isEmpty { Text(listSummary).sbText(.meta) }
                }
                .padding(.bottom, SBLayout.labelGap)
                if !draft.entries.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(draft.entries) { entry in
                            entryRow(entry)
                        }
                        .reorderable()
                    }
                    .reorderContainer(for: WorkoutDraft.Entry.self) { difference in
                        let destination: WorkoutDraft.Entry.ID? = switch difference.destination.position {
                        case .before(let id): id
                        case .end: nil
                        }
                        withAnimation(SBMotion.standard) { draft.move(difference.sources, before: destination) }
                    }
                    .background(SBColor.surface, in: RoundedRectangle(cornerRadius: SBRadius.box))
                    .sensoryFeedback(.selection, trigger: draft.entries.map(\.groupKey))
                }
            }
            Button(String(localized: "Add from library")) { addingExercises = true }
                .buttonStyle(.sbDashed)
        }
    }

    private var listSummary: String {
        let seconds = draft.entries.reduce(0) { total, entry in
            total + Self.estimate(entry, exercise: context.model(for: entry.exerciseID) as? Exercise, defaultRest: defaultRest)
        }
        return "\(draft.entries.count) · ~\(Format.minutes(max(1, seconds / 60)))"
    }

    private static func estimate(_ entry: WorkoutDraft.Entry, exercise: Exercise?, defaultRest: Int) -> Int {
        guard let exercise else { return 0 }
        let rest = entry.restSeconds ?? exercise.defaultRestSeconds ?? defaultRest
        return SetPlan.estimatedSeconds(entry.sets, tracking: exercise.tracking, rest: rest)
    }

    private func entryRow(_ entry: WorkoutDraft.Entry) -> some View {
        let index = draft.entries.firstIndex { $0.id == entry.id } ?? 0
        let exercise = context.model(for: entry.exerciseID) as? Exercise
        let groupDescription = groupDescription(at: index)
        let details = [exercise?.equipmentKind.label, exercise?.muscleGroup?.name]
        return HStack(spacing: SBSpace.s12) {
            Button { editingEntry = entry } label: {
                HStack(spacing: SBSpace.s12) {
                    Text(String(format: "%02d", index + 1)).sbText(.meta)
                        .frame(width: SBSize.Icon.tall, alignment: .leading)
                    VStack(alignment: .leading, spacing: SBSpace.s4) {
                        Text(exercise?.name ?? "").sbText(.bodyLarge)
                        Text(details.compactMap(\.self).joined(separator: " · ")).sbText(.meta)
                        if !entry.note.isEmpty { Text(entry.note).sbText(.bodySmall).lineLimit(2) }
                    }
                    Spacer(minLength: 0)
                    Text(SetPlan.compact(entry.sets, tracking: exercise?.tracking ?? .weightReps, unit: unit))
                        .sbText(.value, color: SBColor.accent)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(SBPressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityValue(groupDescription ?? "")
            .accessibilityHint(String(localized: "Edits sets and targets"))

            SBIconButton(.close, label: String(localized: "Remove \(exercise?.name ?? "")"), color: SBColor.textMuted,
                         alignment: .trailing) {
                withAnimation(SBMotion.standard) {
                    draft.entries.removeAll { $0.id == entry.id }
                    draft.normalizeGroups()
                }
            }
        }
        .padding(.horizontal, SBLayout.groupPadding)
        .frame(minHeight: SBSize.Control.row + SBSpace.s4)
        .background(SBColor.surface)
        .contentShape(.dragPreview, RoundedRectangle(cornerRadius: SBRadius.box))
        .overlay(alignment: .topLeading) {
            if index > 0 { boundary(above: index) }
        }
        .accessibilityActions {
            if index > 0 { Button(String(localized: "Move up")) { move(entry, by: -1) } }
            if index < draft.entries.count - 1 { Button(String(localized: "Move down")) { move(entry, by: 1) } }
            if draft.linkChoice(index) != nil { Button(String(localized: "Link with next")) { requestLink(index) } }
            if let group = draft.group(containing: index) {
                Button(ExerciseGroups.isCircuit(group) ? String(localized: "Remove from circuit") : String(localized: "Remove from superset")) {
                    regroup { $0.unlink(index) }
                }
            }
        }
    }

    /// The edge between the row at `index` and the one above it, drawn over both rows: a hairline
    /// with a link control centred on the row numbers. Linked rows lose the hairline and show the
    /// group's icon in tobacco (a link for a superset, a ring for a circuit), so a group reads as
    /// one block; rows that aren't linked show a muted link to tap.
    private func boundary(above index: Int) -> some View {
        let upper = index - 1
        let group = draft.isLinkedWithNext(upper) ? draft.group(containing: upper) : nil
        return ZStack(alignment: .leading) {
            if group == nil {
                SBDivider().padding(.leading, SBLayout.groupPadding).allowsHitTesting(false)
            }
            Button {
                if group == nil { requestLink(upper) } else { regroup { $0.unlinkWithNext(upper) } }
            } label: {
                SBIconView(group.map { ExerciseGroups.isCircuit($0) ? .circuit : .link } ?? .link,
                           color: group == nil ? SBColor.textMuted : SBColor.accent)
                    .padding(SBSpace.s4)
                    .background(SBColor.surface, in: Circle())
                    .frame(width: SBSize.touchTarget, height: SBSize.touchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SBPressStyle(scales: true))
            // Centred on the row numbers' column.
            .padding(.leading, SBLayout.groupPadding + SBSize.Icon.tall / 2 - SBSize.touchTarget / 2)
            .accessibilityLabel(group == nil
                ? String(localized: "Link \(exerciseName(at: upper)) with \(exerciseName(at: index))")
                : String(localized: "Unlink \(exerciseName(at: upper)) and \(exerciseName(at: index))"))
            .accessibilityIdentifier("link-\(upper)")
        }
        .frame(height: SBSize.touchTarget)
        // Centred on the edge between the rows (offset moves the tap area with it).
        .offset(y: -SBSize.touchTarget / 2)
    }

    /// Two free rows become a superset and a free row joins its neighbour's group; when both are
    /// already in groups the intent is unclear, so the screen asks.
    private func requestLink(_ index: Int) {
        switch draft.linkChoice(index) {
        case .superset: regroup { $0.link(index, as: .superset) }
        case .extendGroup: regroup { $0.link(index, as: .circuit) }
        case .ambiguous: choosingLink = index
        case nil: break
        }
    }

    private var isChoosingLink: Binding<Bool> {
        Binding { choosingLink != nil } set: { if !$0 { choosingLink = nil } }
    }

    private func exerciseName(at index: Int) -> String {
        guard draft.entries.indices.contains(index) else { return "" }
        return (context.model(for: draft.entries[index].exerciseID) as? Exercise)?.name ?? ""
    }

    /// What VoiceOver hears for a grouped row: its superset partner, or its place in the circuit.
    private func groupDescription(at index: Int) -> String? {
        guard let group = draft.group(containing: index) else { return nil }
        if let partner = ExerciseGroups.partner(of: index, in: draft.entries.map(\.groupKey)) {
            return String(localized: "Superset with \(exerciseName(at: partner))")
        }
        return String(localized: "Circuit, \(index - group.lowerBound + 1) of \(group.count)")
    }

    private func move(_ entry: WorkoutDraft.Entry, by offset: Int) {
        guard let index = draft.entries.firstIndex(where: { $0.id == entry.id }) else { return }
        let target = index + offset
        guard draft.entries.indices.contains(target) else { return }
        withAnimation(SBMotion.standard) {
            draft.entries.swapAt(index, target)
            draft.normalizeGroups()
        }
    }

    private func regroup(_ change: (inout WorkoutDraft) -> Void) {
        withAnimation(SBMotion.standard) { change(&draft) }
    }

    // MARK: Schedule

    private var schedule: some View {
        let names = calendar.veryShortStandaloneWeekdaySymbols
        let fullNames = calendar.standaloneWeekdaySymbols
        return VStack(alignment: .leading, spacing: SBSpace.s10) {
            chooseDateButton.padding(.bottom, SBLayout.sectionGap - SBSpace.s10)
            Text("Repeat on").sbText(.eyebrow).accessibilityAddTraits(.isHeader)
            HStack(spacing: SBSpace.s6) {
                ForEach(Weekdays.ordered(calendar: calendar), id: \.self) { weekday in
                    let isOn = draft.repeatWeekdays.contains(weekday)
                    Button {
                        if isOn { draft.repeatWeekdays.remove(weekday) } else { draft.repeatWeekdays.insert(weekday) }
                    } label: {
                        Text(names[weekday - 1])
                            .sbText(.button, color: isOn ? SBColor.onAccent : SBColor.textMuted)
                            .frame(maxWidth: .infinity, minHeight: SBSize.Control.compact)
                            .background { RoundedRectangle(cornerRadius: SBRadius.box).fill(isOn ? SBColor.accent : .clear) }
                            .overlay {
                                RoundedRectangle(cornerRadius: SBRadius.box)
                                    .strokeBorder(isOn ? SBColor.accent : SBColor.line, lineWidth: SBStroke.hairline)
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(SBPressStyle(scales: true))
                    .animation(SBMotion.standard, value: isOn)
                    .sensoryFeedback(.selection, trigger: isOn)
                    .accessibilityLabel(fullNames[weekday - 1])
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }

            if !draft.dates.isEmpty {
                SBSection(title: String(localized: "Also on")) {
                    ForEach(draft.dates.sorted(), id: \.self) { date in
                        SBRow {
                            Text(Self.dayText(date)).sbText(.bodyLarge)
                        } trailing: {
                            SBIconButton(.close, label: String(localized: "Remove \(date.formatted(date: .abbreviated, time: .omitted))"),
                                         color: SBColor.textMuted, alignment: .trailing) {
                                draft.dates.remove(date)
                            }
                        }
                    }
                }
                .padding(.top, SBSpace.s14)
            }
        }
    }

    /// Shows the chosen day once there is one; the planner's day arrives already chosen.
    private var chooseDateButton: some View {
        Button { pickingDate = true } label: {
            Text(draft.chosenDate.map(Self.dayText) ?? String(localized: "Choose date"))
        }
        .buttonStyle(.sbDashed(showsAdd: draft.chosenDate == nil))
        .accessibilityLabel(String(localized: "Choose date"))
        .accessibilityValue(draft.chosenDate.map(Self.dayText) ?? "")
        .accessibilityHint(String(localized: "Opens the calendar"))
    }

    nonisolated private static func dayText(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }

    // MARK: Plan it

    /// Editing a saved workout without picking a day is still a valid change, so it saves in place.
    private var savesWithoutPlanning: Bool { workout != nil && draft.chosenDate == nil }

    /// The last step of the form, scrolling with it; fills once the workout can be saved (and,
    /// for Plan it, a day is chosen).
    @ViewBuilder private var planButton: some View {
        if savesWithoutPlanning {
            Button(String(localized: "Save"), action: save)
                .buttonStyle(.sbPrimary)
                .disabled(!canSave)
                .accessibilityHint(canSave ? "" : String(localized: "Add a name and at least one exercise"))
        } else {
            Button(String(localized: "Plan it"), action: plan)
                .buttonStyle(.sbPrimary)
                .disabled(!draft.canPlan)
                .accessibilityHint(planHint)
        }
    }

    private var planHint: String {
        if draft.chosenDate == nil { return String(localized: "Choose a date first") }
        if !canSave { return String(localized: "Add a name and at least one exercise") }
        return String(localized: "Saves the workout and shows it in your plan")
    }

    // MARK: Actions

    private func cancel() {
        if hasChanges { confirmingDiscard = true } else { dismiss() }
    }

    private func save() {
        guard canSave else { return }
        draft.save(into: workout, context: context)
        dismiss()
    }

    /// Planning is the last step: it saves and shows the chosen day's week in Plan.
    private func plan() {
        guard draft.canPlan, let date = draft.chosenDate else { return }
        draft.save(into: workout, context: context)
        showInPlan(date)
    }

    // MARK: Delete

    /// Sessions that would be lost by deleting the workout outright.
    private var historyCount: Int { workout?.sessions.count ?? 0 }

    /// A running session can't lose its workout mid-set, so only archiving is offered then.
    private var isInProgress: Bool { workout?.sessions.contains { !$0.isFinished } ?? false }

    private func archive() {
        guard let workout else { return }
        SessionActions.archive(workout, in: context)
        dismiss()
    }

    /// Deletes once the screen is gone, so nothing on it reads the workout after it's erased.
    private func deletePermanently() {
        deletingOnDisappear = true
        dismiss()
    }
}

// MARK: - Date sheet

/// Picks a day to plan a workout on.
struct PlanDateSheet: View {
    /// What is being planned, when the title alone doesn't say.
    var eyebrow: String?
    let onPick: (Date) -> Void
    let onCancel: () -> Void

    @State private var date = Calendar.current.startOfDay(for: .now)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SBSheetHeader(title: String(localized: "Plan on a date"), eyebrow: eyebrow, actionTitle: String(localized: "Cancel"), action: onCancel)
            SBCalendar(selected: date) { date = $0 }
                .padding(.top, SBSpace.s8)
            Button(String(localized: "Plan it")) { onPick(date) }
                .buttonStyle(.sbPrimary(.compact))
                .padding(.top, SBSpace.s16)
        }
    }
}

// MARK: - Choose date sheet

/// Picks the day to plan a workout on, past days included. Tapping a day chooses it and closes
/// the sheet, so there's no confirm button; tapping the chosen day again clears it.
private struct ChooseDateSheet: View {
    let chosen: Date?
    let calendar: Calendar
    let onPick: (Date?) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SBSheetHeader(title: String(localized: "Choose date"), actionTitle: String(localized: "Cancel"), action: onCancel)
            SBCalendar(selected: chosen, calendar: calendar) { day in
                onPick(chosen.map { calendar.isDate($0, inSameDayAs: day) } == true ? nil : day)
            }
            .padding(.top, SBSpace.s8)
        }
    }
}

#if DEBUG
#Preview("Build workout") {
    NavigationStack { WorkoutBuilderScreen(route: WorkoutBuilderRoute()) }
        .modelContainer(SampleData.previewContainer())
        .environment(CoachService())
        .preferredColorScheme(.dark)
}

#Preview("Build workout · from the planner") {
    NavigationStack { WorkoutBuilderScreen(route: WorkoutBuilderRoute(plannedDate: .now.addingTimeInterval(86_400))) }
        .modelContainer(SampleData.previewContainer())
        .environment(CoachService())
        .preferredColorScheme(.dark)
}

#Preview("Edit workout · superset") {
    let container = SampleData.previewContainer()
    let workout = try? container.mainContext.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.name == "Lower body" })).first
    let entries = workout?.templateEntries ?? []
    entries.prefix(2).forEach { $0.groupKey = "A" }
    return NavigationStack { WorkoutBuilderScreen(route: WorkoutBuilderRoute(workoutID: workout?.persistentModelID)) }
        .modelContainer(container)
        .environment(CoachService())
        .preferredColorScheme(.dark)
}

#Preview("Build workout · largest text") {
    NavigationStack { WorkoutBuilderScreen(route: WorkoutBuilderRoute()) }
        .modelContainer(SampleData.previewContainer())
        .environment(CoachService())
        .dynamicTypeSize(.accessibility5)
        .preferredColorScheme(.dark)
}
#endif
