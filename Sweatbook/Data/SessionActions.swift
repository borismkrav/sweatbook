import Foundation
import SwiftData

/// Creating, finishing and discarding workout sessions — the one place sessions are written.
enum SessionActions {
    /// The session in progress, if any. Only one runs at a time.
    static func activeSession(in context: ModelContext) -> WorkoutSession? {
        var descriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.endedAt == nil },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    /// Starts `workout` now. Given an earlier `day` it was planned for, the session is dated on
    /// that day at the current time of day, so doing a missed workout late fills its day on the
    /// plan instead of adding a second one today.
    static func start(
        _ workout: Workout, in context: ModelContext, at date: Date = .now, plannedFor day: Date? = nil,
        calendar: Calendar = .current
    ) -> WorkoutSession {
        start(.workout(workout), in: context, at: date, plannedFor: day, calendar: calendar)
    }

    /// Starts `subject` now, dated as `start(_:in:at:plannedFor:calendar:)` describes. A single
    /// exercise gets a session of its own, with no workout, holding a copy of its targets, so
    /// changing them mid-session never changes the plan.
    static func start(
        _ subject: SessionSubject, in context: ModelContext, at date: Date = .now, plannedFor day: Date? = nil,
        calendar: Calendar = .current
    ) -> WorkoutSession {
        var startedAt = date
        if let day, calendar.startOfDay(for: day) < calendar.startOfDay(for: date) {
            let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: day), to: calendar.startOfDay(for: date)).day ?? 0
            startedAt = calendar.date(byAdding: .day, value: -days, to: date) ?? date
        }
        let session = WorkoutSession(workout: subject.workout, startedAt: startedAt)
        context.insert(session)
        if case .exercise(let planned) = subject, let entry = planned.copy() {
            context.insert(entry)
            entry.sessionOnly = session
        }
        context.saveReportingFailure()
        prepareState(for: session, in: context)
        return session
    }

    /// Ends the session and stops its stopwatch, keeping the time it ran. A session dated on an
    /// earlier planned day ends on that day too, shifted back by the same whole days, so it
    /// never spans the days in between. No real session runs a full day, so a span of a day or
    /// more can only come from that shift.
    static func finish(_ session: WorkoutSession, at date: Date = .now, calendar: Calendar = .current) {
        let shift = calendar.dateComponents([.day], from: session.startedAt, to: date).day ?? 0
        session.endedAt = shift > 0 ? calendar.date(byAdding: .day, value: -shift, to: date) ?? date : date
        session.restEndsAt = nil
        if let context = session.modelContext, let state = state(of: session, in: context) {
            state.stopwatch.pause(at: date)
        }
        session.modelContext?.saveReportingFailure()
    }

    /// Deletes a session and everything logged in it, with a single exercise's own entry. An
    /// unsaved one-off workout with no other sessions goes with it, since nothing else refers to
    /// it, unless it is still on the plan.
    static func discard(_ session: WorkoutSession, in context: ModelContext) {
        let workout = session.workout
        deleteState(of: [session], in: context)
        context.delete(session)
        if let workout, !workout.isSaved, workout.scheduledDates.isEmpty,
           workout.sessions.allSatisfy({ $0.persistentModelID == session.persistentModelID }) {
            context.delete(workout)
        }
        context.saveReportingFailure()
    }

    /// Removes a workout from lists and the plan. Its sessions stay, so history and stats are unchanged.
    static func archive(_ workout: Workout, in context: ModelContext) {
        workout.isArchived = true
        context.saveReportingFailure()
    }

    /// Erases a workout and, through its cascade rules, every session, logged set and scheduled
    /// date that belongs to it. Exercises are shared with other workouts and are left alone.
    static func deletePermanently(_ workout: Workout, in context: ModelContext) {
        deleteState(of: workout.sessions, in: context)
        context.delete(workout)
        context.saveReportingFailure()
    }

    // MARK: Live state

    nonisolated static func state(of session: WorkoutSession, in context: ModelContext) -> SessionState? {
        var descriptor = FetchDescriptor(predicate: SessionState.belonging(to: session.persistentModelID))
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    /// Gives a session its state row: new sessions on start, older ones when first opened.
    @discardableResult
    static func prepareState(for session: WorkoutSession, in context: ModelContext) -> SessionState {
        if let existing = state(of: session, in: context) { return existing }
        // Identifiers are stored, so the session must have its permanent one first.
        context.saveReportingFailure()
        let state = SessionState(sessionID: session.persistentModelID)
        context.insert(state)
        context.saveReportingFailure()
        return state
    }

    /// Nothing cascades to `SessionState`, so it goes by hand with its sessions.
    private static func deleteState(of sessions: [WorkoutSession], in context: ModelContext) {
        for session in sessions {
            if let state = state(of: session, in: context) { context.delete(state) }
        }
    }

    static func begin(_ state: SessionState, at date: Date = .now) {
        state.stopwatch.start(at: date)
        state.modelContext?.saveReportingFailure()
    }

    static func pause(_ state: SessionState, at date: Date = .now) {
        state.stopwatch.pause(at: date)
        state.modelContext?.saveReportingFailure()
    }

    static func setElapsed(_ seconds: Int, in state: SessionState, at date: Date = .now) {
        state.stopwatch.setElapsed(TimeInterval(seconds), at: date)
        state.modelContext?.saveReportingFailure()
    }

    /// Starts a rest of `seconds` now; zero clears any rest.
    static func startRest(_ session: WorkoutSession, state: SessionState, seconds: Int, at date: Date = .now) {
        session.restEndsAt = seconds > 0 ? date.addingTimeInterval(TimeInterval(seconds)) : nil
        state.runningRestSeconds = max(0, seconds)
        session.modelContext?.saveReportingFailure()
    }

    /// Keeps a single cardio effort as one set, so history, review and the plan read it like any
    /// other: the stopwatch's time, with the distance or reps from `value`. Recording again
    /// replaces it rather than adding a second.
    static func recordEffort(of entry: WorkoutExercise, value: SetValue, in session: WorkoutSession,
                             state: SessionState, at date: Date = .now) {
        guard let context = session.modelContext else { return }
        let seconds = state.stopwatch.elapsedSeconds(at: date)
        if let existing = SessionProgress.sets(of: entry, in: session).first {
            existing.weightKilograms = value.weightKilograms
            existing.reps = value.reps
            existing.meters = value.meters
            existing.seconds = seconds
            existing.loggedAt = date
        } else {
            context.insert(LoggedSet(session: session, entry: entry, index: 0, weightKilograms: value.weightKilograms,
                                     reps: value.reps, seconds: seconds, meters: value.meters, loggedAt: date))
        }
        context.saveReportingFailure()
    }

    /// Deletes a logged set and closes the gap so later sets keep their numbers in order.
    static func deleteSet(_ set: LoggedSet, in context: ModelContext) {
        if let session = set.session, let entry = set.entry {
            for later in SessionProgress.sets(of: entry, in: session) where later.index > set.index {
                later.index -= 1
            }
        }
        context.delete(set)
        context.saveReportingFailure()
    }

    static func setRestLength(_ seconds: Int, in state: SessionState) {
        state.restSeconds = seconds
        state.modelContext?.saveReportingFailure()
    }

    static func cancelRest(_ session: WorkoutSession) {
        session.restEndsAt = nil
        session.modelContext?.saveReportingFailure()
    }

    /// Plans `count` sets of `entry` for this session only; the workout's target is untouched.
    static func setPlannedSets(_ count: Int, of entry: WorkoutExercise, in state: SessionState) {
        let key = StoredIdentifier.key(entry.persistentModelID)
        if let existing = state.setCounts.first(where: { $0.entryKey == key }) {
            existing.count = count
        } else {
            // An exercise added mid-session may not have its permanent identifier yet.
            state.modelContext?.saveReportingFailure()
            let setCount = SessionSetCount(entryID: entry.persistentModelID, count: count)
            state.modelContext?.insert(setCount)
            setCount.state = state
        }
        state.modelContext?.saveReportingFailure()
    }

    /// Moves the session's exercises with `ids` to just before `destination` (nil = the end),
    /// keeping their order, like Build workout does. The new order is the workout's too, the way an
    /// exercise added mid-session joins it, so it's there next time. The session's exercises trade
    /// their existing positions, so removed entries and other sessions' own exercises keep theirs.
    /// A group keeps the exercises still side by side; one dropped into its middle splits it. The
    /// current exercise stays current wherever it lands.
    static func move(_ ids: [PersistentIdentifier], before destination: PersistentIdentifier?, in session: WorkoutSession) {
        let entries = SessionProgress.entries(for: session)
        let moving = entries.filter { ids.contains($0.persistentModelID) }
        // Dropped back onto itself: nothing moves.
        guard !moving.isEmpty, !(destination.map(ids.contains) ?? false) else { return }
        let current = entries.indices.contains(session.currentPosition) ? entries[session.currentPosition] : nil
        var reordered = entries.filter { !ids.contains($0.persistentModelID) }
        let insertion = destination.flatMap { id in reordered.firstIndex { $0.persistentModelID == id } } ?? reordered.endIndex
        reordered.insert(contentsOf: moving, at: insertion)
        guard reordered.map(\.persistentModelID) != entries.map(\.persistentModelID) else { return }

        let keys = ExerciseGroups.normalized(reordered.map(\.groupKey))
        for (entry, (position, key)) in zip(reordered, zip(entries.map(\.position), keys)) {
            entry.position = position
            if entry.groupKey != key { entry.groupKey = key }
        }
        if let current, let index = reordered.firstIndex(where: { $0.persistentModelID == current.persistentModelID }) {
            session.currentPosition = index
        }
        session.modelContext?.saveReportingFailure()
    }

    /// Adds `exercise` mid-session: to the workout, so it's there next time, or for a single
    /// exercise, to this session only. Returns the entry to log it against.
    @discardableResult
    static func add(_ exercise: Exercise, to session: WorkoutSession, in context: ModelContext) -> WorkoutExercise {
        if let workout = session.workout { return add(exercise, to: workout, in: context) }
        let nextPosition = (session.sessionOnlyEntries.map(\.position).max() ?? -1) + 1
        let entry = WorkoutExercise.defaults(for: exercise, position: nextPosition)
        context.insert(entry)
        entry.sessionOnly = session
        return entry
    }

    /// Adds `exercise` to a workout, restoring a previously removed entry for the same exercise so
    /// its sessions list it again. A session in progress picks it up too, since it reads the
    /// workout's entries.
    @discardableResult
    static func add(_ exercise: Exercise, to workout: Workout, in context: ModelContext) -> WorkoutExercise {
        let nextPosition = (workout.entries.map(\.position).max() ?? -1) + 1
        if let removed = workout.entries.first(where: {
            $0.isRemoved && $0.sessionOnly == nil && $0.exercise?.persistentModelID == exercise.persistentModelID
        }) {
            removed.isRemoved = false
            removed.position = nextPosition
            return removed
        }
        let entry = WorkoutExercise.defaults(for: exercise, position: nextPosition)
        entry.workout = workout
        context.insert(entry)
        return entry
    }
}

extension WorkoutExercise {
    /// A new entry with starting targets that suit how the exercise is tracked.
    static func defaults(for exercise: Exercise, position: Int) -> WorkoutExercise {
        switch exercise.tracking {
        case .weightReps: WorkoutExercise(exercise: exercise, position: position, targetSets: 3, targetReps: 10)
        case .repsOnly: WorkoutExercise(exercise: exercise, position: position, targetSets: 3, targetReps: 12)
        case .time: WorkoutExercise(exercise: exercise, position: position, targetSets: 3, targetReps: nil, targetSeconds: 45)
        case .distance: WorkoutExercise(exercise: exercise, position: position, targetSets: 1, targetReps: nil, targetMeters: 5000)
        }
    }

    /// A new, unattached entry for the same exercise with the same targets, rest and note; nil
    /// when the exercise is gone.
    func copy() -> WorkoutExercise? {
        guard let exercise else { return nil }
        let copy = WorkoutExercise(
            exercise: exercise, position: position, targetSets: targetSets, targetReps: targetReps,
            targetWeightKilograms: targetWeightKilograms, targetSeconds: targetSeconds, targetMeters: targetMeters
        )
        copy.restSeconds = restSeconds
        copy.setTargetsData = setTargetsData
        copy.note = note
        return copy
    }
}
