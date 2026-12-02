import SwiftData
import SwiftUI
import UIKit

/// 03 Live session — time the workout, log sets against last time, rest between them, move
/// through the workout. Used mid-set and one-handed: the controls sit at the bottom, numbers are
/// large, the screen stays awake, and everything is saved as it happens so leaving never loses a set.
/// Back and the tab bar leave the session running (Home offers Resume); only End finishes or discards it.
/// A finished session opens on the same screen to review: its sets can be edited, nothing more logged.
struct LiveSessionScreen: View {
    let sessionID: PersistentIdentifier

    @Environment(\.modelContext) private var context
    /// This session's live state: at most one row.
    @Query private var states: [SessionState]

    init(sessionID: PersistentIdentifier) {
        self.sessionID = sessionID
        _states = Query(filter: SessionState.belonging(to: sessionID))
    }

    var body: some View {
        if let session = context.model(for: sessionID) as? WorkoutSession, !session.isDeleted,
           session.workout != nil || session.singleEntry != nil {
            if let state = states.first {
                LiveSessionView(session: session, state: state)
            } else {
                // A session from before live state existed gets it on first open.
                SBColor.bg.ignoresSafeArea()
                    .toolbar(.hidden, for: .navigationBar)
                    .task {
                        guard !session.isDeleted else { return }
                        SessionActions.prepareState(for: session, in: context)
                    }
            }
        } else {
            SBScreen {
                SBHeader(String(localized: "Session")) { SBBackButton() }
            } content: {
                EmptyStateView(label: String(localized: "Workout deleted"),
                               message: String(localized: "This session is no longer in your history."))
                    .padding(.top, SBLayout.headerGap)
            }
        }
    }
}

private struct LiveSessionView: View {
    @Bindable var session: WorkoutSession
    let state: SessionState

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var profiles: [UserProfile]

    /// Numbers for the next set of each exercise, once adjusted.
    @State private var values: [PersistentIdentifier: SetValue] = [:]
    @State private var sheet: LiveSheet?
    @State private var confirmingEnd = false
    @State private var confirmingDelete = false
    @State private var askingToSave = false
    @State private var loggedCount = 0
    @State private var personalBests = 0
    @State private var restsFinished = 0
    /// The height the sets area scrolls in, so its content can fill it on tall screens.
    @State private var setsViewportHeight: CGFloat = 0
    /// Discarding waits until the screen has gone, so nothing reads the deleted session.
    @State private var discardOnClose = false

    private var unit: WeightUnit { profiles.first?.unit ?? .pounds }
    private var defaultRest: Int { profiles.first?.defaultRestSeconds ?? 120 }
    private var entries: [WorkoutExercise] { SessionProgress.entries(for: session) }
    private var index: Int { min(max(0, session.currentPosition), max(0, entries.count - 1)) }
    private var entry: WorkoutExercise? { entries.indices.contains(index) ? entries[index] : nil }
    /// Never begun and nothing logged: leaving needs no confirmation and keeps nothing.
    private var isUntouched: Bool { !session.isFinished && !state.stopwatch.hasStarted && session.sets.isEmpty }
    /// A finished session opened from Home or Plan: sets can be edited, but nothing runs or is logged.
    private var isReviewing: Bool { session.isFinished }
    /// "Delete from saved workouts" applies only to a workout that's in the saved list.
    private var canDeleteSavedWorkout: Bool { session.workout.map { $0.isSaved && !$0.isArchived } ?? false }
    /// A single cardio exercise is timed as one effort, with no sets.
    private var isSingleCardio: Bool { SessionProgress.isSingleCardio(session, entries: entries) }
    /// Finishing needs something to keep: a logged set, or a cardio effort that has been timed.
    private var canFinish: Bool { !session.sets.isEmpty || (isSingleCardio && state.stopwatch.hasStarted) }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let entry, isSingleCardio {
                cardioEffort(for: entry)
            } else {
                setsBody
            }
        }
        .background(SBColor.bg.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = !isReviewing }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            if discardOnClose || isUntouched { SessionActions.discard(session, in: context) }
        }
        .sensoryFeedback(trigger: state.stopwatch.isRunning) { _, running in running ? .start : .stop }
        .sensoryFeedback(.success, trigger: loggedCount)
        .sensoryFeedback(.success, trigger: restsFinished)
        .sensoryFeedback(.impact(weight: .heavy), trigger: personalBests)
        .sbSheet(item: $sheet) { sheet in sheetContent(sheet) }
        .confirmationDialog(String(localized: "End workout?"), isPresented: $confirmingEnd, titleVisibility: .visible) {
            if canFinish {
                Button(String(localized: "Finish workout")) { finishSession() }
            }
            Button(String(localized: "Discard workout"), role: .destructive) { deleteSession() }
            if canDeleteSavedWorkout {
                Button(String(localized: "Delete from saved workouts"), role: .destructive) { deleteSavedWorkout() }
            }
            Button(String(localized: "Keep going"), role: .cancel) {}
        } message: {
            Text(endMessage)
        }
        .confirmationDialog(String(localized: "Delete \(session.name)?"), isPresented: $confirmingDelete,
                            titleVisibility: .visible) {
            Button(String(localized: "Delete this session"), role: .destructive) { deleteSession() }
            if canDeleteSavedWorkout {
                Button(String(localized: "Delete from saved workouts"), role: .destructive) { deleteSavedWorkout() }
            }
            Button(String(localized: "Cancel"), role: .cancel) {}
        } message: {
            Text(deleteMessage)
        }
        .alert(String(localized: "Save “\(session.name)” to your workouts?"), isPresented: $askingToSave) {
            Button(String(localized: "Save workout")) {
                session.workout?.isSaved = true
                SessionActions.finish(session)
                dismiss()
            }
            Button(String(localized: "Don’t save"), role: .cancel) {
                SessionActions.finish(session)
                dismiss()
            }
        } message: {
            Text(saveMessage)
        }
    }

    // MARK: Sets

    /// The stopwatch, the current exercise's sets and the controls to log them. Everything above
    /// the steppers scrolls as one, so a short screen or large text still reaches every set; the
    /// steppers, the primary button and End stay pinned in the thumb zone. On a tall screen the
    /// scrolled content fills the space, with rest and Up next resting on the pinned controls.
    @ViewBuilder private var setsBody: some View {
        if let entry {
            let shown = SessionProgress.shownPositions(at: index, in: entries)
            let group = SessionProgress.group(at: index, in: entries) ?? shown
            let circuit = ExerciseGroups.isCircuit(group) ? group : nil
            ScrollView {
                VStack(spacing: 0) {
                    timeBar
                    SessionProgressBar(entries: entries, shown: group, session: session, state: state)
                    if let circuit {
                        CircuitStrip(entries: entries, circuit: circuit, index: index, session: session, state: state) { position in
                            withAnimation(SBMotion.standard) { session.currentPosition = position }
                        }
                        .padding(.top, SBSpace.s20)
                    }
                    if shown.count > 1, !dynamicTypeSize.isAccessibilitySize {
                        supersetColumns(shown)
                    } else {
                        ForEach(Array(zip(shown, entries[shown])), id: \.1.persistentModelID) { position, item in
                            if position > shown.lowerBound { supersetLink.padding(.top, SBSpace.s10) }
                            exercise(item, at: position, isGrouped: shown.count > 1, isCompact: false,
                                     isFirst: position == shown.lowerBound && circuit == nil)
                        }
                    }
                    Spacer(minLength: SBSpace.s12)
                    VStack(spacing: SBSpace.s10) {
                        if isReviewing {
                            nextCard(next: reviewNext)
                        } else {
                            restControl(for: entry)
                            nextCard(next: SessionProgress.nextIncomplete(after: group.upperBound - 1, in: entries, session: session,
                                                                          state: state, excluding: group))
                        }
                    }
                }
                .padding(.horizontal, SBLayout.sideMargin)
                .frame(minHeight: setsViewportHeight, alignment: .top)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.height } action: { _, height in
                setsViewportHeight = height
            }
            Group {
                if isReviewing { reviewControls } else { controls(for: entry) }
            }
            .padding(.top, SBSpace.s10)
        } else if isReviewing {
            timeBar.padding(.horizontal, SBLayout.sideMargin)
            EmptyStateView(label: String(localized: "No exercises"), message: String(localized: "Nothing was logged in this session."))
                .padding(SBLayout.sideMargin)
            Spacer()
            emptySessionActionButton
        } else {
            timeBar.padding(.horizontal, SBLayout.sideMargin)
            EmptyStateView(label: String(localized: "No exercises"), message: String(localized: "Add one to get going."),
                           actionTitle: String(localized: "Add exercise")) { sheet = .add }
                .padding(SBLayout.sideMargin)
            Spacer()
            emptySessionActionButton
        }
    }

    /// One exercise of the screen: its name, note and sets. Both exercises of a superset show at
    /// once; the steppers and Log set act on the current one (`index`), and tapping the other
    /// makes it current.
    private func exercise(_ item: WorkoutExercise, at position: Int, isGrouped: Bool, isCompact: Bool, isFirst: Bool) -> some View {
        let isActive = position == index
        let partner = isGrouped ? ExerciseGroups.partner(of: position, in: entries.map(\.groupKey)).map { entries[$0].name } : nil
        return VStack(alignment: .leading, spacing: 0) {
            ExerciseTitle(entry: item, isGrouped: isGrouped, isActive: isActive, partner: partner) {
                withAnimation(SBMotion.standard) { session.currentPosition = position }
            }
            .padding(.top, isFirst ? SBSpace.s28 : SBSpace.s10)
            SetList(
                entry: item,
                session: session,
                state: state,
                current: currentValue(for: item),
                unit: unit,
                isReviewing: isReviewing,
                isActive: isActive || isReviewing,
                isCompact: isCompact,
                onEdit: { sheet = .editSet($0) },
                onDelete: { SessionActions.deleteSet($0, in: context) },
                onAddSet: { changeSetCount(of: item, by: 1) },
                onRemoveSet: { changeSetCount(of: item, by: -1) }
            )
            .padding(.top, SBSpace.s12)
        }
    }

    /// A superset side by side, the link in the gutter between the names. The one being logged
    /// stands slightly forward and its partner slightly back, each scaled from its outer edge so
    /// neither crowds the gutter. At accessibility text sizes the pair stacks instead.
    private func supersetColumns(_ shown: Range<Int>) -> some View {
        HStack(alignment: .top, spacing: SBSpace.s12) {
            ForEach(Array(zip(shown, entries[shown])), id: \.1.persistentModelID) { position, item in
                let isFirst = position == shown.lowerBound
                if !isFirst { supersetLink.padding(.top, SBSpace.s28 + SBSpace.s8).fixedSize() }
                exercise(item, at: position, isGrouped: true, isCompact: true, isFirst: true)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .scaleEffect(isReviewing ? 1 : position == index ? SBScale.current : SBScale.waiting,
                                 anchor: isFirst ? .topLeading : .topTrailing)
            }
        }
        .animation(reduceMotion ? nil : SBMotion.standard, value: index)
    }

    /// Joins the two exercises of a superset. VoiceOver hears the pairing on each exercise's name instead.
    private var supersetLink: some View {
        SBIconView(.link, color: SBColor.accent)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var timeBar: some View {
        if isReviewing {
            FinishedTimeBar(seconds: SessionProgress.finishedSeconds(of: session, state: state))
        } else {
            StopwatchBar(stopwatch: state.stopwatch, toggle: toggleStopwatch)
        }
    }

    // MARK: Header

    /// Back leaves a live session running. Ending or deleting it is the one action under the
    /// primary button, so it can't be confused with leaving.
    private var header: some View {
        SBHeader("") {
            SBBackButton()
        }
        .overlay {
            if !entries.isEmpty, !isSingleCardio {
                // Shares the header with Back, so at large sizes it shrinks rather than truncates.
                Text(String(localized: "Exercise \(index + 1) of \(entries.count)")).sbText(.meta)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, SBSize.touchTarget)
            }
        }
        .padding(.horizontal, SBLayout.sideMargin)
    }

    // MARK: Controls

    /// The pinned thumb-zone controls; rest and Up next scroll above them in `setsBody`.
    private func controls(for entry: WorkoutExercise) -> some View {
        let complete = SessionProgress.isComplete(entry, in: session, state: state)
        let advance = SessionProgress.advance(from: index, in: entries, session: session, state: state)
        return VStack(spacing: SBSpace.s10) {
            if !complete {
                steppers(for: entry)
            }
            Button(primaryTitle(complete: complete, advance: advance)) {
                primaryAction(entry: entry, complete: complete, advance: advance)
            }
            .buttonStyle(.sbPrimary(.large))
            sessionActionButton
        }
        .padding(.horizontal, SBLayout.sideMargin)
        .padding(.bottom, SBSpace.s12)
    }

    /// The exercise after this one while reviewing; nil on the last.
    private var reviewNext: Int? { index + 1 < entries.count ? index + 1 : nil }

    /// Reviewing steps through the exercises in order; the last one closes the screen.
    private var reviewControls: some View {
        VStack(spacing: SBSpace.s10) {
            Button(reviewNext == nil ? String(localized: "Done") : String(localized: "Next exercise")) {
                if let next = reviewNext {
                    withAnimation(SBMotion.standard) { session.currentPosition = next }
                } else {
                    dismiss()
                }
            }
            .buttonStyle(.sbPrimary(.large))
            sessionActionButton
        }
        .padding(.horizontal, SBLayout.sideMargin)
        .padding(.bottom, SBSpace.s12)
    }

    /// The same slot on every session screen, always last below the primary action so it's never
    /// a stray tap: End while live (finish early, discard), Delete once done.
    private var sessionActionButton: some View {
        Group {
            if isReviewing {
                Button(String(localized: "Delete workout")) { confirmingDelete = true }
                    .accessibilityHint(String(localized: "Delete this session or the saved workout"))
                    .accessibilityIdentifier("delete-workout")
            } else {
                Button(String(localized: "End workout")) {
                    if isUntouched { dismiss() } else { confirmingEnd = true }
                }
                .accessibilityHint(String(localized: "Finish or discard this workout"))
                .accessibilityIdentifier("end-workout")
            }
        }
        .buttonStyle(SBTextButtonStyle(color: SBColor.destructive))
        .frame(maxWidth: .infinity)
    }

    private var emptySessionActionButton: some View {
        sessionActionButton
            .padding(.horizontal, SBLayout.sideMargin)
            .padding(.vertical, SBSpace.s12)
    }

    private func primaryTitle(complete: Bool, advance: Int?) -> String {
        guard complete else { return String(localized: "Log set") }
        return advance == nil ? String(localized: "Finish workout") : String(localized: "Next exercise")
    }

    private func primaryAction(entry: WorkoutExercise, complete: Bool, advance: Int?) {
        if complete {
            if let advance {
                withAnimation(SBMotion.standard) { session.currentPosition = advance }
            } else {
                finishSession()
            }
        } else {
            log(entry)
        }
    }

    /// The rest counting down with Cancel, or, between rests, its length with Start.
    @ViewBuilder private func restControl(for entry: WorkoutExercise) -> some View {
        if let endsAt = session.restEndsAt, endsAt > .now {
            RestTimerBar(endsAt: endsAt, duration: state.runningRestSeconds) {
                SessionActions.cancelRest(session)
            } onFinish: {
                SessionActions.cancelRest(session)
                restsFinished += 1
            }
        } else {
            RestSetter(seconds: restSeconds(for: entry)) { steps in
                SessionActions.setRestLength(SessionProgress.adjustedRest(restSeconds(for: entry), by: steps), in: state)
            } edit: {
                sheet = .rest(entry)
            } start: {
                SessionActions.startRest(session, state: state, seconds: restSeconds(for: entry))
            }
        }
    }

    /// Side by side while both values fit; stacked at large text sizes so neither is cut short.
    private func steppers(for entry: WorkoutExercise) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: SBSpace.s10) { stepperControls(for: entry) }
            VStack(spacing: SBSpace.s10) { stepperControls(for: entry) }
        }
    }

    @ViewBuilder private func stepperControls(for entry: WorkoutExercise) -> some View {
        let value = currentValue(for: entry)
        Group {
            switch entry.tracking {
            case .weightReps:
                SessionStepper(label: String(localized: "Weight"), value: "\(Format.weightNumber(kilograms: value.weightKilograms ?? 0, unit: unit)) \(unit.symbol)") {
                    adjust(entry) { $0.weightKilograms = max(0, unit.kilograms(fromDisplay: unit.displayWeight(fromKilograms: $0.weightKilograms ?? 0) - unit.weightStep)) }
                } increment: {
                    adjust(entry) { $0.weightKilograms = unit.kilograms(fromDisplay: unit.displayWeight(fromKilograms: $0.weightKilograms ?? 0) + unit.weightStep) }
                } edit: {
                    sheet = .type(.weight, entry)
                }
                repsStepper(entry, value: value)
            case .repsOnly:
                repsStepper(entry, value: value)
            case .time:
                SessionStepper(label: String(localized: "Time"), value: Format.clock(seconds: value.seconds ?? 0)) {
                    adjust(entry) { $0.seconds = max(5, ($0.seconds ?? 30) - 5) }
                } increment: {
                    adjust(entry) { $0.seconds = ($0.seconds ?? 30) + 5 }
                } edit: {
                    sheet = .type(.time, entry)
                }
            case .distance:
                SessionStepper(label: String(localized: "Distance"), value: Format.distance(meters: value.meters ?? 0, unit: unit)) {
                    adjust(entry) { $0.meters = max(0, unit.meters(fromDisplay: unit.displayDistance(fromMeters: $0.meters ?? 0) - unit.distanceStep)) }
                } increment: {
                    adjust(entry) { $0.meters = unit.meters(fromDisplay: unit.displayDistance(fromMeters: $0.meters ?? 0) + unit.distanceStep) }
                } edit: {
                    sheet = .type(.distance, entry)
                }
            }
        }
    }

    private func repsStepper(_ entry: WorkoutExercise, value: SetValue) -> some View {
        SessionStepper(label: String(localized: "Reps"), value: String(localized: "\(value.reps ?? 0) reps")) {
            adjust(entry) { $0.reps = max(0, ($0.reps ?? 0) - 1) }
        } increment: {
            adjust(entry) { $0.reps = ($0.reps ?? 0) + 1 }
        } edit: {
            sheet = .type(.reps, entry)
        }
    }

    private func nextCard(next: Int?) -> some View {
        let done = entries.filter { SessionProgress.isComplete($0, in: session, state: state) }.count
        let label = next == nil
            ? String(localized: "Last exercise · \(done) of \(entries.count) done")
            : String(localized: "Up next · \(done) of \(entries.count) done")
        let upcoming = next.map { entries[$0] }
        return Button { sheet = .list } label: {
            HStack(spacing: SBSpace.s12) {
                if let upcoming { ExerciseThumbnail(exercise: upcoming.exercise) }
                VStack(alignment: .leading, spacing: SBSpace.s4) {
                    Text(label).sbText(.meta)
                    Text(upcoming?.name ?? String(localized: "All exercises")).sbText(.bodyLarge).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // The prescription is what's read at a glance, so the name gives way to it.
                if let upcoming { Text(upcoming.scheme(unit: unit)).sbText(.meta).fixedSize() }
                SBIconView(.chevronRight, color: SBColor.textMuted)
            }
            .padding(.horizontal, SBLayout.cardPaddingCompact)
            .padding(.vertical, SBSpace.s10)
            .frame(minHeight: SBSize.Control.rowLarge)
            .background(SBColor.surface, in: RoundedRectangle(cornerRadius: SBRadius.box))
            .overlay { RoundedRectangle(cornerRadius: SBRadius.box).strokeBorder(SBColor.line, lineWidth: SBStroke.hairline) }
            .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "Shows every exercise in this session"))
    }

    private var saveMessage: String {
        isSingleCardio
            ? String(localized: "Saving lets you plan and repeat it. Your time stays in your history either way, and you can save it from Home later.")
            : String(localized: "Saving lets you plan and repeat it. Your sets stay in your history either way, and you can save it from Home later.")
    }

    // MARK: Single cardio

    /// One continuous effort with no sets: the stopwatch is its time, large enough to read
    /// mid-run, with distance or reps (when the exercise tracks them) and the controls in the
    /// thumb zone. Tapping the clock types the time, for an effort timed elsewhere or started
    /// late. Finished, it shows what was kept, and tapping it corrects it.
    private func cardioEffort(for entry: WorkoutExercise) -> some View {
        VStack(spacing: 0) {
            // The clock sits centered in the space above the controls; a long name that leaves
            // no room for that falls back to scrolling.
            ViewThatFits(in: .vertical) {
                VStack(spacing: SBSpace.s28) {
                    cardioTitle(for: entry)
                    Spacer(minLength: 0)
                    cardioTime(for: entry)
                    Spacer(minLength: 0)
                }
                ScrollView {
                    VStack(spacing: SBSpace.s28) {
                        cardioTitle(for: entry)
                        cardioTime(for: entry)
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            }
            .padding(.top, SBSpace.s28)
            Group {
                if isReviewing { cardioReviewControls } else { cardioControls(for: entry) }
            }
            .padding(.vertical, SBSpace.s12)
        }
        .padding(.horizontal, SBLayout.sideMargin)
    }

    private func cardioTitle(for entry: WorkoutExercise) -> some View {
        Text(entry.name).sbText(.display)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private func cardioTime(for entry: WorkoutExercise) -> some View {
        if isReviewing {
            cardioResult(for: entry)
        } else {
            Button { sheet = .elapsed(entry) } label: {
                EffortClock(stopwatch: state.stopwatch, target: entry.targetValue.formatted(entry.tracking, unit: unit))
            }
            .buttonStyle(SBPressStyle())
            .accessibilityHint(String(localized: "Sets the time"))
        }
    }

    /// The kept effort; the time is the stopwatch's, unless never logged (an older session).
    @ViewBuilder private func cardioResult(for entry: WorkoutExercise) -> some View {
        let effort = SessionProgress.effort(in: session)
        let seconds = effort.seconds ?? SessionProgress.finishedSeconds(of: session, state: state)
        let measure: String? = switch entry.tracking {
        case .time: nil
        default: effort.formatted(entry.tracking, unit: unit)
        }
        let result = EffortResult(seconds: seconds, measure: measure)
        if let set = SessionProgress.sets(of: entry, in: session).first {
            Button { sheet = .editSet(set) } label: { result }
                .buttonStyle(SBPressStyle())
                .accessibilityHint(String(localized: "Edits the result"))
        } else {
            result
        }
    }

    /// BEGIN alone until the clock has time on it (run, or typed by tapping it), then
    /// PAUSE / RESUME beside FINISH.
    private func cardioControls(for entry: WorkoutExercise) -> some View {
        VStack(spacing: SBSpace.s10) {
            if entry.tracking != .time {
                steppers(for: entry)
            }
            if state.stopwatch.hasStarted {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: SBSpace.s10) { pauseButton; finishButton }
                    VStack(spacing: SBSpace.s10) { finishButton; pauseButton }
                }
            } else {
                Button(String(localized: "Begin"), action: toggleStopwatch)
                    .buttonStyle(.sbPrimary(.large))
                    .accessibilityLabel(String(localized: "Begin workout"))
                    .accessibilityIdentifier("stopwatch-toggle")
            }
            sessionActionButton
        }
    }

    private var pauseButton: some View {
        Button(state.stopwatch.isRunning ? String(localized: "Pause") : String(localized: "Resume"), action: toggleStopwatch)
            .buttonStyle(.sbSecondary(.large))
            .accessibilityLabel(state.stopwatch.isRunning ? String(localized: "Pause workout") : String(localized: "Resume workout"))
            .accessibilityIdentifier("stopwatch-toggle")
    }

    private var finishButton: some View {
        Button(String(localized: "Finish"), action: finishSession)
            .buttonStyle(.sbPrimary(.large))
            .accessibilityLabel(String(localized: "Finish workout"))
    }

    private var cardioReviewControls: some View {
        VStack(spacing: SBSpace.s10) {
            Button(String(localized: "Done")) { dismiss() }
                .buttonStyle(.sbPrimary(.large))
            sessionActionButton
        }
    }

    // MARK: Values

    private func currentValue(for entry: WorkoutExercise) -> SetValue {
        values[entry.persistentModelID]
            ?? SessionProgress.startingValue(for: entry, in: session, last: History.lastPerformance(for: entry, excluding: session))
    }

    private func adjust(_ entry: WorkoutExercise, _ change: (inout SetValue) -> Void) {
        var value = currentValue(for: entry)
        change(&value)
        values[entry.persistentModelID] = value
    }

    /// The rest picked on this screen, else the exercise's own.
    private func restSeconds(for entry: WorkoutExercise) -> Int {
        state.restSeconds ?? entry.restSeconds(defaultRest: defaultRest)
    }

    // MARK: Actions

    private func toggleStopwatch() {
        if state.stopwatch.isRunning {
            SessionActions.pause(state)
        } else {
            SessionActions.begin(state)
        }
    }

    /// Logging a set also begins the stopwatch if Begin was skipped, and starts the rest: none
    /// before a drop or between the exercises of a superset round, which moves on to the next one.
    private func log(_ entry: WorkoutExercise) {
        let value = currentValue(for: entry)
        let logged = SessionProgress.sets(of: entry, in: session)
        let step = SessionProgress.nextStep(afterLoggingSet: logged.count, at: index, in: entries, session: session,
                                            state: state, defaultRest: defaultRest)
        let set = LoggedSet(session: session, entry: entry, index: logged.count, weightKilograms: value.weightKilograms,
                            reps: value.reps, seconds: value.seconds, meters: value.meters)
        context.insert(set)
        // The next set starts from its own target (a drop is lighter), not from this one's numbers.
        values[entry.persistentModelID] = nil
        if !state.stopwatch.hasStarted { SessionActions.begin(state) }
        if SessionProgress.isPersonalBest(value, for: entry, excluding: set) { personalBests += 1 }
        SessionActions.startRest(session, state: state, seconds: step.rest)
        if let position = step.position {
            withAnimation(SBMotion.standard) { session.currentPosition = position }
        }
        loggedCount += 1
    }

    /// Add / Remove set change this session's set count only, never the workout's target.
    private func changeSetCount(of entry: WorkoutExercise, by change: Int) {
        if change < 0, !SessionProgress.canRemoveSet(of: entry, in: session, state: state) { return }
        let rows = SessionProgress.rowCount(of: entry, in: session, state: state)
        withAnimation(SBMotion.standard) { SessionActions.setPlannedSets(rows + change, of: entry, in: state) }
    }

    /// A single cardio effort is kept as one set first. Unsaved one-off workouts then ask whether
    /// to save before the session is marked finished; a single exercise isn't a workout, so never asks.
    private func finishSession() {
        if isSingleCardio, let entry {
            SessionActions.recordEffort(of: entry, value: currentValue(for: entry), in: session, state: state)
        }
        if session.workout?.isSaved == false {
            askingToSave = true
        } else {
            SessionActions.finish(session)
            dismiss()
        }
    }

    // MARK: End and delete

    private var endMessage: String {
        let sets = session.sets.count
        let discard = if isSingleCardio {
            state.stopwatch.hasStarted ? String(localized: "Discarding deletes the time you’ve done.") : String(localized: "Nothing is timed yet.")
        } else if sets == 0 {
            String(localized: "Nothing is logged yet.")
        } else {
            String(AttributedString(localized: "Discarding deletes the ^[\(sets) set](inflect: true) you logged.").characters)
        }
        guard canDeleteSavedWorkout else { return discard }
        return discard + " " + String(localized: "Deleting from saved workouts also takes \(session.name) out of your workouts and plan.")
    }

    private var deleteMessage: String {
        let name = session.name
        let sets = session.sets.count
        let thisSession = sets == 0
            ? String(localized: "Deleting this session removes it from your history.")
            : String(AttributedString(localized: "Deleting this session erases the ^[\(sets) set](inflect: true) logged in it.").characters)
        guard canDeleteSavedWorkout else { return thisSession }
        return thisSession + " " + String(localized: "Deleting from saved workouts also takes \(name) out of your workouts and plan; its other sessions stay in your history.")
    }

    /// Deleting waits until the screen has gone, so nothing reads the deleted session.
    private func deleteSession() {
        discardOnClose = true
        dismiss()
    }

    /// Archives rather than erases the workout, so a tap mid-session never wipes its past sessions.
    private func deleteSavedWorkout() {
        if let workout = session.workout { SessionActions.archive(workout, in: context) }
        deleteSession()
    }

    /// An exercise added mid-session joins the workout too, so it's there next time (a single
    /// exercise's session keeps it to itself), and becomes the current exercise.
    private func add(_ exercise: Exercise) {
        let entry = SessionActions.add(exercise, to: session, in: context)
        context.saveReportingFailure()
        if let position = SessionProgress.entries(for: session).firstIndex(where: { $0.persistentModelID == entry.persistentModelID }) {
            session.currentPosition = position
        }
    }

    // MARK: Sheets

    @ViewBuilder private func sheetContent(_ sheet: LiveSheet) -> some View {
        switch sheet {
        case .list:
            SessionListSheet(entries: entries, index: index, session: session, state: state, unit: unit,
                             onPick: { picked in
                                 session.currentPosition = picked
                                 self.sheet = nil
                             },
                             onAdd: isReviewing ? nil : { self.sheet = .add },
                             onMove: isReviewing ? nil : { ids, destination in
                                 withAnimation(SBMotion.standard) { SessionActions.move(ids, before: destination, in: session) }
                             },
                             onClose: { self.sheet = nil })
        case .add:
            AddExerciseSheet(current: entry, existing: entries) { exercise in
                add(exercise)
                self.sheet = nil
            } onBack: {
                self.sheet = .list
            }
        case .editSet(let set):
            EditSetSheet(set: set, unit: unit, isEffort: isSingleCardio) { metric in
                self.sheet = .typeSet(metric, set)
            } onDone: {
                self.sheet = nil
            }
        case .typeSet(let metric, let set):
            // Both ways out go back to the set being edited, not to the session.
            NumberEntrySheet(entry: metric.entry(unit: unit),
                             eyebrow: set.entry.map { isSingleCardio ? $0.name : String(localized: "\($0.name) · Set \(set.index + 1)") } ?? "",
                             value: metric.value(of: set.value, unit: unit)) { typed in
                metric.apply(typed, to: set, unit: unit)
                self.sheet = .editSet(set)
            } onCancel: {
                self.sheet = .editSet(set)
            }
        case .type(let metric, let entry):
            NumberEntrySheet(entry: metric.entry(unit: unit), eyebrow: entry.name,
                             value: metric.value(of: currentValue(for: entry), unit: unit)) { typed in
                adjust(entry) { metric.apply(typed, to: &$0, unit: unit) }
                self.sheet = nil
            } onCancel: {
                self.sheet = nil
            }
        case .elapsed(let entry):
            NumberEntrySheet(entry: .time, eyebrow: entry.name,
                             value: Double(state.stopwatch.elapsedSeconds(at: .now))) { typed in
                SessionActions.setElapsed(Int(typed), in: state)
                self.sheet = nil
            } onCancel: {
                self.sheet = nil
            }
        case .rest(let entry):
            NumberEntrySheet(entry: .rest, eyebrow: entry.name, value: Double(restSeconds(for: entry))) { typed in
                SessionActions.setRestLength(Int(typed), in: state)
                self.sheet = nil
            } onCancel: {
                self.sheet = nil
            }
        }
    }
}

/// Which sheet the live session shows.
enum LiveSheet: Identifiable {
    case list, add
    case editSet(LoggedSet)
    /// Typing a number of the next set for this exercise.
    case type(SetMetric, WorkoutExercise)
    /// Typing a number of a logged set, from its edit sheet.
    case typeSet(SetMetric, LoggedSet)
    /// Typing the rest length.
    case rest(WorkoutExercise)
    /// Typing a single cardio effort's time, for a clock started late or never.
    case elapsed(WorkoutExercise)

    var id: String {
        switch self {
        case .list: "list"
        case .add: "add"
        case .editSet(let set): "edit-\(set.persistentModelID.hashValue)"
        case .type(let metric, let entry): "type-\(metric)-\(entry.persistentModelID.hashValue)"
        case .typeSet(let metric, let set): "type-set-\(metric)-\(set.persistentModelID.hashValue)"
        case .rest(let entry): "rest-\(entry.persistentModelID.hashValue)"
        case .elapsed(let entry): "elapsed-\(entry.persistentModelID.hashValue)"
        }
    }
}

/// A number on a set that can be typed instead of stepped.
enum SetMetric {
    case weight, reps, time, distance

    func entry(unit: WeightUnit) -> NumberEntry {
        switch self {
        case .weight: .weight(unit: unit)
        case .reps: .reps
        case .time: .time
        case .distance: .distance(unit: unit)
        }
    }

    /// The number in display units, as the field starts out.
    func value(of set: SetValue, unit: WeightUnit) -> Double {
        switch self {
        case .weight: unit.displayWeight(fromKilograms: set.weightKilograms ?? 0)
        case .reps: Double(set.reps ?? 0)
        case .time: Double(set.seconds ?? 0)
        case .distance: unit.displayDistance(fromMeters: set.meters ?? 0)
        }
    }

    func apply(_ value: Double, to set: inout SetValue, unit: WeightUnit) {
        switch self {
        case .weight: set.weightKilograms = unit.kilograms(fromDisplay: value)
        case .reps: set.reps = Int(value)
        case .time: set.seconds = Int(value)
        case .distance: set.meters = unit.meters(fromDisplay: value)
        }
    }

    func apply(_ value: Double, to set: LoggedSet, unit: WeightUnit) {
        switch self {
        case .weight: set.weightKilograms = unit.kilograms(fromDisplay: value)
        case .reps: set.reps = Int(value)
        case .time: set.seconds = Int(value)
        case .distance: set.meters = unit.meters(fromDisplay: value)
        }
    }
}
