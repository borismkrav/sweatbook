import SwiftData
import SwiftUI

/// 02 Plan — the week (or month) of workouts: done, today, planned, rest. Weekly repeats come
/// from each workout; any day can also get a one-off workout or a single exercise.
struct PlanScreen: View {
    var now: Date = .now
    /// A day to bring into view (a workout just planned elsewhere); cleared once shown.
    @Binding var focus: Date?

    init(now: Date = .now, focus: Binding<Date?> = .constant(nil)) {
        self.now = now
        _focus = focus
    }

    @Environment(\.navigate) private var navigate
    @Environment(\.modelContext) private var context
    @Query private var profiles: [UserProfile]
    @Query(filter: #Predicate<Workout> { !$0.isArchived }) private var workouts: [Workout]
    @Query private var scheduled: [ScheduledWorkout]
    @Query private var skipped: [SkippedOccurrence]
    @Query(sort: \WorkoutSession.startedAt) private var sessions: [WorkoutSession]

    @State private var view: ViewMode = .week
    @State private var weekOffset = 0
    @State private var monthOffset = 0
    @State private var planningDay: PlanDay?
    /// Where the day sheet asked to go next; it opens once the sheet is gone.
    @State private var afterPlanningDay: AppRoute?
    @State private var starting: SessionSubject?
    /// The plan day `starting` was opened from, so a missed workout done late lands on its day.
    @State private var startingDay: Date?
    /// The session waiting on the delete confirmation.
    @State private var removing: PlanRemoval?
    /// A single exercise's targets being edited.
    @State private var editingTargets: WorkoutDraft.Entry?
    @State private var isSwiping = false

    enum ViewMode: Hashable { case week, month }

    private var calendar: Calendar { UserProfile.calendar(for: profiles.first) }

    private var unit: WeightUnit { profiles.first?.unit ?? .pounds }
    private var defaultRest: Int { profiles.first?.defaultRestSeconds ?? 120 }


    var body: some View {
        SBScreen {
            HStack {
                SBSegmented(options: [(ViewMode.week, String(localized: "Week")), (.month, String(localized: "Month"))],
                            selection: $view.animation(SBMotion.standard), fillsWidth: false)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(String(localized: "View"))
                Spacer()
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    titleRow.padding(.top, SBSpace.s32)
                    subRow.padding(.top, SBSpace.s6)
                }
                .simultaneousGesture(swipeToStep)
                switch view {
                case .week: weekList.padding(.top, SBSpace.s18)
                case .month: monthGrid.padding(.top, SBSpace.s18)
                }
            }
        }
        .safeAreaInset(edge: .bottom) { addWorkoutBar }
        .sensoryFeedback(.selection, trigger: view == .week ? weekOffset : monthOffset)
        .sbSheet(item: $planningDay, onDismiss: {
            if let afterPlanningDay { navigate(afterPlanningDay) }
            afterPlanningDay = nil
        }) { day in
            PlanDaySheet(day: day.date, workouts: workouts.filter(\.isSaved)) { workout in
                context.insert(ScheduledWorkout(workout: workout, date: day.date))
                planningDay = nil
            } onBuild: {
                afterPlanningDay = .workoutBuilder(WorkoutBuilderRoute(plannedDate: day.date))
                planningDay = nil
            } onAddExercise: {
                afterPlanningDay = .planExercise(day.date)
                planningDay = nil
            } onClose: {
                planningDay = nil
            }
        }
        .sbSheet(item: $editingTargets) { entry in
            EntryTargetsSheet(
                entry: entry,
                exercise: context.model(for: entry.exerciseID) as? Exercise,
                unit: unit,
                defaultRest: defaultRest,
                onSave: { updated in
                    if let id = updated.entryID, let stored = context.model(for: id) as? WorkoutExercise {
                        updated.apply(to: stored)
                        context.saveReportingFailure()
                    }
                    editingTargets = nil
                },
                onCancel: { editingTargets = nil }
            )
        }
        .confirmationDialog(String(localized: "Delete from plan?"), item: $removing, titleVisibility: .visible) { removal in
            removalActions(removal)
        } message: { removal in
            Text(removal.message)
        }
        .startsSession($starting, plannedFor: startingDay)
        .onChange(of: focus, initial: true) { _, date in
            guard let date else { return }
            withAnimation(SBMotion.standard) {
                view = .week
                weekOffset = Planner.weekOffset(of: date, from: now, calendar: calendar)
            }
            focus = nil
        }
    }

    // MARK: Add to plan

    /// A workout is built with its own date; a single exercise asks for a date after it's picked.
    private var addWorkoutBar: some View {
        Menu {
            Button(String(localized: "New workout"), systemImage: "square.stack") {
                navigate(.workoutBuilder(WorkoutBuilderRoute()))
            }
            Button(String(localized: "Single exercise"), systemImage: "figure.run") {
                navigate(.planExercise(nil))
            }
        } label: {
            Text("Add to plan")
        }
        .menuStyle(.button)
        .buttonStyle(.sbDashed)
        .accessibilityHint(String(localized: "Adds a workout or a single exercise"))
        .padding(.horizontal, SBLayout.sideMargin)
        .padding(.top, SBSpace.s12)
        .padding(.bottom, SBSpace.s12)
        .background(SBColor.bg)
    }

    // MARK: Title

    private var titleRow: some View {
        HStack(spacing: SBSpace.s8) {
            Text(heading).sbText(.display)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            SBIconButton(.chevronLeft, label: view == .week ? String(localized: "Previous week") : String(localized: "Previous month"),
                         style: .circle) { step(-1) }
            SBIconButton(.chevronRight, label: view == .week ? String(localized: "Next week") : String(localized: "Next month"),
                         style: .circle) { step(1) }
        }
    }

    private var subRow: some View {
        HStack(spacing: SBSpace.s12) {
            Text(subtitle).sbText(.meta)
            Spacer(minLength: 0)
            if (view == .week ? weekOffset : monthOffset) != 0 {
                Button(String(localized: "Back to today")) {
                    withAnimation(SBMotion.standard) {
                        weekOffset = 0
                        monthOffset = 0
                    }
                }
                .buttonStyle(.sbText)
            }
        }
        .frame(minHeight: SBSpace.s28)
    }

    /// Swiping left moves forward, right moves back. Runs alongside the scroll view and only
    /// fires for clearly horizontal drags, so vertical scrolling is unaffected. Rows that can be
    /// deleted leave it out: a horizontal swipe there reveals Delete, the way a list row does.
    private var swipeToStep: some Gesture {
        DragGesture(minimumDistance: 24) // token-exempt: gesture threshold, not a layout value
            .onChanged { drag in
                if !isSwiping, isHorizontal(drag.translation) { isSwiping = true }
            }
            .onEnded { drag in
                if abs(drag.translation.width) > 60, isHorizontal(drag.translation) { // token-exempt: gesture threshold
                    step(drag.translation.width < 0 ? 1 : -1)
                }
                releaseSwipe()
            }
    }

    private func isHorizontal(_ translation: CGSize) -> Bool {
        abs(translation.width) > abs(translation.height) * 2 // token-exempt: gesture threshold
    }

    /// The row under the finger still receives the touch-up after a swipe, so taps are ignored
    /// until just after the gesture ends.
    private func releaseSwipe() {
        Task {
            try? await Task.sleep(for: .milliseconds(250)) // token-exempt: outlasts the touch-up
            isSwiping = false
        }
    }

    private func unlessSwiping(_ action: @escaping () -> Void) -> () -> Void {
        { if !isSwiping { action() } }
    }

    private func step(_ direction: Int) {
        withAnimation(SBMotion.standard) {
            if view == .week { weekOffset += direction } else { monthOffset += direction }
        }
    }

    private var heading: String {
        switch view {
        case .week:
            switch weekOffset {
            case 0: String(localized: "This week")
            case -1: String(localized: "Last week")
            case 1: String(localized: "Next week")
            default: String(localized: "Week \(calendar.component(.weekOfYear, from: weekStart))")
            }
        case .month:
            monthStart.formatted(calendar.isDate(monthStart, equalTo: now, toGranularity: .year)
                                 ? .dateTime.month(.wide) : .dateTime.month(.wide).year())
        }
    }

    private var subtitle: String {
        switch view {
        case .week:
            let days = weekDays
            let count = days.flatMap { items(on: $0) }.count
            let range = "\(days[0].formatted(.dateTime.day(.twoDigits).month(.abbreviated))) — \(days[6].formatted(.dateTime.day(.twoDigits).month(.abbreviated)))"
            return count == 1 ? String(localized: "\(range) · 1 session") : String(localized: "\(range) · \(count) sessions")
        case .month:
            let all = monthDays.flatMap { items(on: $0) }
            let done = all.filter { $0.state == .done }.count
            let planned = all.filter { $0.state == .planned || $0.state == .today }.count
            return String(localized: "\(done) done · \(planned) planned")
        }
    }

    // MARK: Dates

    private var weekStart: Date {
        let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        return calendar.date(byAdding: .weekOfYear, value: weekOffset, to: start) ?? start
    }

    private var weekDays: [Date] {
        (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
    }

    private var monthStart: Date {
        let start = calendar.dateInterval(of: .month, for: now)?.start ?? now
        return calendar.date(byAdding: .month, value: monthOffset, to: start) ?? start
    }

    private var monthDays: [Date] {
        guard let range = calendar.range(of: .day, in: .month, for: monthStart) else { return [] }
        return range.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: monthStart) }
    }

    private func items(on day: Date) -> [PlanItem] {
        Planner.items(on: day, workouts: workouts, scheduled: scheduled, sessions: sessions, skipped: skipped,
                      now: now, calendar: calendar)
    }

    // MARK: Week

    private var weekList: some View {
        SBSection {
            ForEach(weekDays, id: \.self) { day in
                let dayItems = items(on: day)
                if dayItems.isEmpty {
                    PlanRestRow(day: day, isToday: calendar.isDate(day, inSameDayAs: now),
                                plan: unlessSwiping { planningDay = PlanDay(date: calendar.startOfDay(for: day)) })
                        .simultaneousGesture(swipeToStep)
                } else {
                    ForEach(Array(dayItems.enumerated()), id: \.element.id) { position, item in
                        PlanItemRow(day: day, showsDay: position == 0, item: item,
                                    open: unlessSwiping { open(item, on: day) },
                                    edit: unlessSwiping { edit(item) }) {
                            removing = PlanRemoval(subject: item.subject, day: calendar.startOfDay(for: day), calendar: calendar)
                        }
                        .simultaneousGesture(swipeToStep, isEnabled: !item.canBeRemoved)
                    }
                }
            }
        }
    }

    /// A done row opens the session it was finished in; any other row starts its workout or exercise.
    private func open(_ item: PlanItem, on day: Date) {
        if let session = item.session {
            navigate(.liveSession(session.persistentModelID))
        } else {
            startingDay = day
            starting = item.subject
        }
    }

    /// A workout opens in Build workout; a single exercise edits its targets in place.
    private func edit(_ item: PlanItem) {
        switch item.subject {
        case .workout(let workout): navigate(.workoutBuilder(WorkoutBuilderRoute(workoutID: workout.persistentModelID)))
        case .exercise(let entry): editingTargets = .editing(entry)
        }
    }

    // MARK: Delete

    @ViewBuilder private func removalActions(_ removal: PlanRemoval) -> some View {
        switch removal.subject {
        case .workout(let workout) where removal.hasLaterSessions:
            Button(String(localized: "Delete this session"), role: .destructive) {
                withAnimation(SBMotion.standard) {
                    Planner.removeSession(of: workout, on: removal.day, in: context, calendar: calendar)
                }
            }
            Button(String(localized: "Delete all future sessions"), role: .destructive) {
                withAnimation(SBMotion.standard) {
                    Planner.removeSessions(of: workout, from: removal.day, now: now, in: context, calendar: calendar)
                }
            }
        case .workout(let workout):
            Button(String(localized: "Delete session"), role: .destructive) {
                withAnimation(SBMotion.standard) {
                    Planner.removeSession(of: workout, on: removal.day, in: context, calendar: calendar)
                }
            }
        case .exercise(let entry):
            Button(String(localized: "Delete session"), role: .destructive) {
                withAnimation(SBMotion.standard) { Planner.unplan(entry, in: context) }
            }
        }
        Button(String(localized: "Cancel"), role: .cancel) {}
    }

    // MARK: Month

    private var monthGrid: some View {
        let leading = (calendar.component(.weekday, from: monthStart) - calendar.firstWeekday + 7) % 7
        let columns = Array(repeating: GridItem(.flexible(), spacing: SBSpace.s6), count: 7) // token-exempt: one column per weekday
        let symbols = Weekdays.ordered(calendar: calendar).map { calendar.veryShortStandaloneWeekdaySymbols[$0 - 1] }
        return SBSection {
            VStack(spacing: SBSpace.s8) {
            LazyVGrid(columns: columns, spacing: SBSpace.s6) {
                ForEach(Array(symbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol).sbText(.meta)
                }
            }
            .accessibilityHidden(true)

            LazyVGrid(columns: columns, spacing: SBSpace.s6) {
                ForEach(0..<leading, id: \.self) { _ in Color.clear.frame(height: SBSize.Control.fieldCompact) }
                ForEach(monthDays, id: \.self) { day in
                    MonthCell(day: day, items: items(on: day), isToday: calendar.isDate(day, inSameDayAs: now),
                              open: unlessSwiping {
                        if let week = calendar.dateInterval(of: .weekOfYear, for: day)?.start,
                           let current = calendar.dateInterval(of: .weekOfYear, for: now)?.start {
                            weekOffset = calendar.dateComponents([.weekOfYear], from: current, to: week).weekOfYear ?? 0
                            withAnimation(SBMotion.standard) { view = .week }
                        }
                    })
                }
            }
            }
            .padding(.vertical, SBSpace.s14)
        } footer: {
            legend
        }
        .simultaneousGesture(swipeToStep)
    }

    private var legend: some View {
        SBChipGroup(spacing: SBSpace.s16) {
            legendItem(String(localized: "Done"), kind: .strength, state: .done)
            legendItem(String(localized: "Planned"), kind: .strength, state: .planned)
            ForEach(WorkoutType.allCases, id: \.self) { type in
                legendItem(type.label, kind: type.mark, state: .done)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "Legend"))
    }

    private func legendItem(_ title: String, kind: SBWorkoutKind, state: SBTypeMark.State) -> some View {
        HStack(spacing: SBSpace.s6) {
            SBTypeMark(kind: kind, state: state, size: SBSize.Mark.xs)
            Text(title).sbText(.meta)
        }
    }
}

/// A day picked for planning, as a sheet item.
struct PlanDay: Identifiable {
    let date: Date
    var id: Date { date }
}

/// A planned session the person asked to delete, waiting on their confirmation.
struct PlanRemoval {
    let subject: SessionSubject
    /// Start of the session's day.
    let day: Date
    /// A repeating workout, or one planned on later dates too, also offers removing those.
    let hasLaterSessions: Bool

    init(subject: SessionSubject, day: Date, calendar: Calendar = .current) {
        self.subject = subject
        self.day = day
        hasLaterSessions = subject.workout.map { Planner.hasLaterSessions(of: $0, after: day, calendar: calendar) } ?? false
    }

    /// What stays behind, so deleting from the plan never reads as deleting the workout or the history.
    var message: String {
        switch subject {
        case .exercise(let entry):
            String(localized: "\(entry.name) comes off your plan. Sessions you’ve done stay in your history.")
        case .workout(let workout) where !workout.isSaved:
            String(localized: "\(workout.name) isn’t saved, so it’s deleted once it’s off the plan.")
        case .workout(let workout) where hasLaterSessions:
            String(localized: "\(workout.name) stays in your workouts. Sessions you’ve done stay in your history.")
        case .workout(let workout):
            String(localized: "\(workout.name) stays in your workouts.")
        }
    }
}

// MARK: - Rows

private struct PlanDayLabel: View {
    let day: Date
    let isToday: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: SBSpace.s4) {
            Text(day.formatted(.dateTime.weekday(.abbreviated)))
            Text(day.formatted(.dateTime.day(.twoDigits)))
        }
        .sbText(.meta, color: isToday ? SBColor.accent : SBColor.textMuted)
        .frame(width: SBSpace.s32 + SBSpace.s4, alignment: .leading)
    }
}

private struct PlanItemRow: View {
    let day: Date
    let showsDay: Bool
    let item: PlanItem
    let open: () -> Void
    /// Edits the workout, or a single exercise's targets.
    let edit: () -> Void
    /// Asks to delete the session from the plan.
    let remove: () -> Void

    private var isToday: Bool { item.state == .today }

    /// An unsaved one-off workout can be kept; a single exercise is never a workout.
    private var unsavedWorkout: Workout? { item.subject.workout.flatMap { $0.isSaved ? nil : $0 } }

    /// A done single exercise is a session, not something to edit; its targets were the plan's.
    private var canEdit: Bool { item.subject.workout != nil || item.state != .done }

    private var editTitle: String {
        item.subject.workout == nil ? String(localized: "Edit targets") : String(localized: "Edit workout")
    }

    var body: some View {
        Button(action: open) { content }
            .buttonStyle(SBPressStyle())
            .accessibilityValue(stateLabel)
            .accessibilityHint(hint)
            .accessibilityIdentifier("plan-\(item.name)")
            .swipeActions(edge: .trailing) {
                if item.canBeRemoved {
                    Button(String(localized: "Delete"), systemImage: "trash", role: .destructive, action: remove)
                }
            }
            .contextMenu {
                if let unsavedWorkout {
                    Button(String(localized: "Save to my workouts"), systemImage: "square.and.arrow.down") { unsavedWorkout.isSaved = true }
                }
                if canEdit {
                    Button(editTitle, systemImage: "pencil", action: edit)
                }
                if item.canBeRemoved {
                    Button(String(localized: "Delete from plan"), systemImage: "trash", role: .destructive, action: remove)
                }
            }
            .accessibilityActions {
                if let unsavedWorkout {
                    Button(String(localized: "Save to my workouts")) { unsavedWorkout.isSaved = true }
                }
                if canEdit { Button(editTitle, action: edit) }
                if item.canBeRemoved { Button(String(localized: "Delete from plan"), action: remove) }
            }
    }

    private var hint: String {
        switch (item.state == .done, item.subject.workout == nil) {
        case (true, false): String(localized: "Opens the finished workout")
        case (false, false): String(localized: "Opens the workout")
        case (true, true): String(localized: "Opens the finished session")
        case (false, true): String(localized: "Starts the exercise")
        }
    }

    private var content: some View {
        HStack(spacing: SBSpace.s18) {
            PlanDayLabel(day: day, isToday: Calendar.current.isDateInToday(day))
                .opacity(showsDay ? 1 : 0)
                .accessibilityHidden(!showsDay)
            SBTypeMark(kind: item.type.mark, state: markState, size: SBSize.Mark.m)
                .frame(width: SBSize.Mark.slot)
            VStack(alignment: .leading, spacing: SBSpace.s4) {
                Text(item.name)
                    .sbText(isToday ? .itemTitleStrong : .itemTitle, color: item.state == .skipped ? SBColor.textMuted : SBColor.text)
                Text(item.summaryWithFolder).sbText(.meta)
            }
            Spacer(minLength: 0)
            SBIconView(.chevronRight, color: SBColor.textMuted).accessibilityHidden(true)
        }
        .frame(minHeight: SBSize.Control.rowXLarge)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var markState: SBTypeMark.State {
        switch item.state {
        case .done: .done
        case .today: .today
        case .planned, .skipped: .planned
        }
    }

    /// The row shows state only through its mark, so VoiceOver hears it here.
    private var stateLabel: String {
        switch item.state {
        case .done: String(localized: "Done")
        case .today: String(localized: "Today")
        case .skipped: String(localized: "Skipped")
        case .planned: String(localized: "Planned")
        }
    }
}

private struct PlanRestRow: View {
    let day: Date
    let isToday: Bool
    let plan: () -> Void

    var body: some View {
        Button(action: plan) {
            HStack(spacing: SBSpace.s18) {
                PlanDayLabel(day: day, isToday: isToday)
                Text("Rest").sbText(.itemTitle, color: SBColor.textMuted)
                Spacer(minLength: 0)
            }
            .frame(minHeight: SBSize.Control.rowXLarge)
            .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle())
        .accessibilityLabel(String(localized: "\(day.formatted(.dateTime.weekday(.wide).day().month())), rest"))
        .accessibilityHint(String(localized: "Plans a workout on this day"))
    }
}

private struct MonthCell: View {
    let day: Date
    let items: [PlanItem]
    let isToday: Bool
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(spacing: SBSpace.s6) {
                Text(day.formatted(.dateTime.day()))
                    .sbText(.meta, color: isToday ? SBColor.accent : SBColor.textMuted)
                ZStack { mark }
                    .frame(width: SBSize.Icon.m, height: SBSize.Icon.m)
            }
            .frame(maxWidth: .infinity, minHeight: SBSize.Control.fieldCompact)
            .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle())
        .accessibilityLabel(accessibilityText)
        .accessibilityHint(String(localized: "Shows this week"))
    }

    @ViewBuilder private var mark: some View {
        if let first = items.first {
            let state: SBTypeMark.State = isToday ? .today : (first.state == .done ? .done : .planned)
            SBTypeMark(kind: first.type.mark, state: state, size: SBSize.Mark.m)
        } else if day < Calendar.current.startOfDay(for: .now) {
            SBTypeMark(kind: .rest, size: SBSize.Mark.m)
        }
    }

    private var accessibilityText: String {
        let date = day.formatted(.dateTime.month(.wide).day())
        guard !items.isEmpty else { return String(localized: "\(date), rest") }
        let names = items.map { "\($0.name), \($0.state == .done ? String(localized: "done") : String(localized: "planned"))" }
        return "\(date), \(names.joined(separator: "; "))"
    }
}

// MARK: - Plan a day

private struct PlanDaySheet: View {
    let day: Date
    let workouts: [Workout]
    let onPick: (Workout) -> Void
    let onBuild: () -> Void
    let onAddExercise: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SBSheetHeader(title: day.formatted(.dateTime.weekday(.wide).day().month(.wide)),
                          eyebrow: String(localized: "Plan a workout"),
                          actionTitle: String(localized: "Cancel"), action: onClose)
            if workouts.isEmpty {
                Text("You don’t have any saved workouts yet.").sbText(.body, color: SBColor.textMuted)
                    .padding(.top, SBSpace.s16)
            } else {
                VStack(spacing: 0) {
                    ForEach(workouts.sorted { $0.name < $1.name }) { workout in
                        SBRadioRow(workout.name, isSelected: false, note: workout.summary(), detail: workout.folderName) {
                            onPick(workout)
                        }
                    }
                }
                .sbRuleAbove()
                .padding(.top, SBSpace.s16)
            }
            Button(String(localized: "Build a new workout"), action: onBuild)
                .buttonStyle(.sbDashed)
                .padding(.top, SBSpace.s16)
            Button(String(localized: "Add a single exercise"), action: onAddExercise)
                .buttonStyle(.sbDashed)
                .accessibilityHint(String(localized: "Plans one exercise, such as a run, without building a workout"))
                .padding(.top, SBSpace.s12)
        }
    }
}

// MARK: - Plan a single exercise

/// Picks one exercise and plans it on its own (a run, the elliptical). From a day it's planned
/// there; from Add to plan the date is chosen next, and Plan then shows that week.
struct PlanExerciseScreen: View {
    let day: Date?

    @Environment(\.modelContext) private var context
    @Environment(\.showInPlan) private var showInPlan
    @State private var choosingDate: Exercise?
    /// The date just planned from the date sheet; Plan shows it once the sheet is gone, so the
    /// screen isn't popped mid-dismissal.
    @State private var plannedDate: Date?

    var body: some View {
        ExercisePicker(title: String(localized: "Plan an exercise"), allowsMultiple: false, closesOnPick: false) { exercises in
            guard let exercise = exercises.first else { return }
            if let day {
                Planner.plan(exercise, on: day, in: context)
                showInPlan(day)
            } else {
                choosingDate = exercise
            }
        }
        .sbSheet(item: $choosingDate, onDismiss: {
            if let plannedDate { showInPlan(plannedDate) }
            plannedDate = nil
        }) { exercise in
            PlanDateSheet(eyebrow: exercise.name) { date in
                Planner.plan(exercise, on: date, in: context)
                plannedDate = date
                choosingDate = nil
            } onCancel: {
                choosingDate = nil
            }
        }
    }
}

#if DEBUG
#Preview("Plan") {
    NavigationStack { PlanScreen() }
        .modelContainer(SampleData.previewContainer())
        .preferredColorScheme(.dark)
}

#Preview("Plan · largest text") {
    NavigationStack { PlanScreen() }
        .modelContainer(SampleData.previewContainer())
        .dynamicTypeSize(.accessibility5)
        .preferredColorScheme(.dark)
}

#Preview("Plan a single exercise") {
    NavigationStack { PlanExerciseScreen(day: nil) }
        .modelContainer(SampleData.previewContainer())
        .preferredColorScheme(.dark)
}
#endif
