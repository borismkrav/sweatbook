import Foundation
import SwiftData

/// Read-only views over a live session: which exercises it has, what's logged, and the numbers
/// to start the next set from. Kept out of the view so it can be tested.
enum SessionProgress {
    /// The session's exercises in order: the workout's template, exercises added for this session
    /// only, and any removed from the workout since that already have sets here. A single
    /// exercise's session has only its own entries.
    static func entries(for session: WorkoutSession) -> [WorkoutExercise] {
        guard let workout = session.workout else { return session.sessionOnlyEntries.sorted { $0.position < $1.position } }
        let loggedIDs = Set(session.sets.compactMap { $0.entry?.persistentModelID })
        return workout.entries
            .filter { entry in
                if let owner = entry.sessionOnly { return owner.persistentModelID == session.persistentModelID }
                return !entry.isRemoved || loggedIDs.contains(entry.persistentModelID)
            }
            .sorted { $0.position < $1.position }
    }

    static func sets(of entry: WorkoutExercise, in session: WorkoutSession) -> [LoggedSet] {
        session.sets
            .filter { $0.entry?.persistentModelID == entry.persistentModelID }
            .sorted { $0.index < $1.index }
    }

    /// Sets `entry` should get this session: the workout's target unless changed with Add / Remove
    /// set (`state`).
    static func plannedSets(of entry: WorkoutExercise, state: SessionState?) -> Int {
        state?.setCount(for: entry) ?? entry.setTargets.count
    }

    /// Rows in the set list: every planned set, and every logged one even past the plan.
    static func rowCount(of entry: WorkoutExercise, in session: WorkoutSession, state: SessionState?) -> Int {
        max(plannedSets(of: entry, state: state), sets(of: entry, in: session).count)
    }

    /// Remove set takes away an upcoming set; logged sets are deleted one by one instead, and at
    /// least one set always stays.
    static func canRemoveSet(of entry: WorkoutExercise, in session: WorkoutSession, state: SessionState?) -> Bool {
        let rows = rowCount(of: entry, in: session, state: state)
        return rows > sets(of: entry, in: session).count && rows > 1
    }

    /// Rest lengths the manual rest control steps through.
    static let restStep = 15
    nonisolated static let restRange = 0...600

    /// `seconds` moved by `steps` rest steps, kept in `restRange`; stepping down from the shortest
    /// rest reaches "No rest".
    static func adjustedRest(_ seconds: Int, by steps: Int) -> Int {
        min(restRange.upperBound, max(restRange.lowerBound, seconds + steps * restStep))
    }

    static func isComplete(_ entry: WorkoutExercise, in session: WorkoutSession, state: SessionState? = nil) -> Bool {
        sets(of: entry, in: session).count >= plannedSets(of: entry, state: state)
    }

    /// The positions on screen with the exercise at `index`: both of its superset, else it alone
    /// (a circuit shows one exercise at a time, with the round above it).
    static func shownPositions(at index: Int, in entries: [WorkoutExercise]) -> Range<Int> {
        guard let run = group(at: index, in: entries), !ExerciseGroups.isCircuit(run) else { return index..<(index + 1) }
        return run
    }

    /// The superset or circuit the exercise at `index` is in, if any.
    static func group(at index: Int, in entries: [WorkoutExercise]) -> Range<Int>? {
        ExerciseGroups.run(containing: index, in: entries.map(\.groupKey))
    }

    /// The round a group is on and how many it has: rounds are sets, so the count is the most
    /// sets any of its exercises has, and the round is the fewest logged among those not done yet.
    static func round(of group: Range<Int>, in entries: [WorkoutExercise], session: WorkoutSession,
                      state: SessionState? = nil) -> (current: Int, total: Int) {
        let members = group.map { entries[$0] }
        let total = members.map { plannedSets(of: $0, state: state) }.max() ?? 0
        let open = members.filter { !isComplete($0, in: session, state: state) }
        let current = open.map { sets(of: $0, in: session).count + 1 }.min() ?? total
        return (min(current, total), total)
    }

    /// The next unfinished exercise after `index`, wrapping around and skipping `excluded` (the
    /// exercises already on screen); nil when everything else is done.
    static func nextIncomplete(after index: Int, in entries: [WorkoutExercise], session: WorkoutSession,
                               state: SessionState? = nil, excluding excluded: Range<Int> = 0..<0) -> Int? {
        guard !entries.isEmpty else { return nil }
        for step in 1...entries.count {
            let candidate = (index + step) % entries.count
            if candidate != index, !excluded.contains(candidate),
               !isComplete(entries[candidate], in: session, state: state) { return candidate }
        }
        return nil
    }

    /// Where Next exercise goes once `index` is done: the next exercise of its group that has sets
    /// left, round again if needed, else the next unfinished exercise after the group. Nil means
    /// the button finishes the workout instead, which it does on the last exercise (or group) even
    /// with an earlier one skipped (the Up next card still leads back to it).
    static func advance(from index: Int, in entries: [WorkoutExercise], session: WorkoutSession,
                        state: SessionState? = nil) -> Int? {
        let group = group(at: index, in: entries) ?? index..<(index + 1)
        let open = group.filter { $0 != index && !isComplete(entries[$0], in: session, state: state) }
        if let next = open.first(where: { $0 > index }) ?? open.first { return next }
        guard group.upperBound < entries.count else { return nil }
        return nextIncomplete(after: group.upperBound - 1, in: entries, session: session, state: state, excluding: group)
    }

    /// Where the next set starts. Sets that are all alike start from the set just logged here,
    /// else the first set last time, else the target, so today's changes carry over. Sets that
    /// differ (a drop, a pyramid) start from their own target, since carrying the last weight over
    /// would undo the plan; a target without a weight takes the same set last time, else the set
    /// just logged.
    static func startingValue(for entry: WorkoutExercise, in session: WorkoutSession, last: LastPerformance?) -> SetValue {
        let logged = sets(of: entry, in: session)
        let targets = entry.setTargets
        guard Set(targets.map(\.value)).count > 1 else {
            if let previous = logged.last { return previous.value }
            if let lastTime = last?.sets.first { return lastTime }
            return entry.targetValue
        }
        let index = logged.count
        var value = entry.setTarget(at: index).value
        if value.weightKilograms == nil, entry.tracking == .weightReps {
            let lastTime = last.flatMap { $0.sets.indices.contains(index) ? $0.sets[index] : nil }
            value.weightKilograms = lastTime?.weightKilograms ?? logged.last?.weightKilograms
        }
        return value
    }

    // MARK: After a set

    /// What happens once a set is logged: the rest that starts, and the exercise shown next when
    /// a superset or circuit moves on (nil stays put).
    struct NextStep: Equatable {
        let rest: Int
        let position: Int?
    }

    /// The step after logging set `setIndex` of the exercise at `index`. A drop follows straight
    /// on, on the same exercise. In a superset or circuit the next exercise of the round follows
    /// with no rest, and the rest comes once the round is done. A set's own planned rest always
    /// applies; otherwise it's the rest picked this session, else the exercise's.
    static func nextStep(afterLoggingSet setIndex: Int, at index: Int, in entries: [WorkoutExercise],
                         session: WorkoutSession, state: SessionState?, defaultRest: Int) -> NextStep {
        let entry = entries[index]
        let planned = plannedSets(of: entry, state: state)
        let dropFollows = setIndex + 1 < planned && entry.setTarget(at: setIndex + 1).kind == .drop
        let move: (index: Int, endsRound: Bool)? = if dropFollows {
            nil
        } else {
            ExerciseGroups.next(after: index, keys: entries.map(\.groupKey), complete: entries.indices.map { other in
                other == index ? setIndex + 1 >= planned : isComplete(entries[other], in: session, state: state)
            })
        }
        let rest = if let plannedRest = SetPlan.plannedRest(after: setIndex, in: entry.setTargets) {
            plannedRest
        } else if let move, !move.endsRound {
            0
        } else {
            state?.restSeconds ?? entry.restSeconds(defaultRest: defaultRest)
        }
        return NextStep(rest: rest, position: move.flatMap { $0.index == index ? nil : $0.index })
    }

    /// True when `value` beats every set ever logged of `entry`'s exercise, in any workout or on its
    /// own (heavier, or more of the tracked measure): a personal best is the person's, not a workout's.
    static func isPersonalBest(_ value: SetValue, for entry: WorkoutExercise, excluding set: LoggedSet? = nil) -> Bool {
        let history = entry.exercise?.loggedSets ?? []
        let others = history.filter { $0.persistentModelID != set?.persistentModelID }.map(\.value)
        guard !others.isEmpty else { return false }
        return others.allSatisfy { value.trend(against: $0, tracking: entry.tracking) == .more }
    }

    // MARK: Single cardio

    /// A single cardio exercise (a run, the elliptical), on its own or as a workout of one, is one
    /// continuous effort: it is timed by the stopwatch and has no sets. Adding a second exercise
    /// turns it back into sets.
    static func isSingleCardio(_ session: WorkoutSession, entries: [WorkoutExercise]) -> Bool {
        session.type == .cardio && entries.count == 1
    }

    /// Everything logged in `session` added up: a single cardio effort's time and distance (or reps).
    static func effort(in session: WorkoutSession) -> SetValue {
        session.sets.reduce(into: SetValue()) { total, set in
            if let seconds = set.seconds { total.seconds = (total.seconds ?? 0) + seconds }
            if let meters = set.meters { total.meters = (total.meters ?? 0) + meters }
            if let reps = set.reps { total.reps = (total.reps ?? 0) + reps }
        }
    }

    /// Time a finished session took: its stopwatch, or start to end for a session whose
    /// stopwatch never ran (logged without Begin, or from before the stopwatch existed).
    static func finishedSeconds(of session: WorkoutSession, state: SessionState) -> Int {
        if state.stopwatch.hasStarted { return state.stopwatch.elapsedSeconds(at: session.endedAt ?? .now) }
        guard let endedAt = session.endedAt else { return 0 }
        return max(0, Int(endedAt.timeIntervalSince(session.startedAt)))
    }
}
