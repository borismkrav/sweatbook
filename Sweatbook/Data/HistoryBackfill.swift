import Foundation
import SwiftData

/// Brings a store written before version 8 into its shape, once it has opened: every migration
/// stage is lightweight (see `SweatbookMigrationPlan`), so data the new relationships need is
/// filled in here. Safe to run on every launch; once done it finds nothing to change.
nonisolated enum HistoryBackfill {
    static func run(_ context: ModelContext) throws {
        try separateSingleExercises(in: context)
        try fillSetHistory(in: context)
    }

    /// Before version 8 a single exercise was planned as an unsaved workout of that one exercise.
    /// Each becomes what a single exercise is now: plan rows holding its targets, and sessions of
    /// their own with no workout, whose sets join the exercise's history unchanged. An unsaved
    /// workout of more exercises is a Coach one-off, or a single exercise something was added to
    /// mid-session, and stays a workout.
    private static func separateSingleExercises(in context: ModelContext) throws {
        // Counted in the store first, so a finished backfill costs one query at launch, not a
        // load of every unsaved workout.
        let candidates = #Predicate<Workout> { !$0.isSaved && $0.entries.count == 1 }
        guard try context.fetchCount(FetchDescriptor(predicate: candidates)) > 0 else { return }
        let singles = try context.fetch(FetchDescriptor(predicate: candidates))
            .filter { $0.entries.first?.exercise != nil }
        guard !singles.isEmpty else { return }

        var moved: [(from: PersistentIdentifier, to: WorkoutExercise, session: WorkoutSession)] = []
        for workout in singles {
            guard let entry = workout.entries.first else { continue }
            for row in Array(workout.scheduledDates) {
                guard let copy = entry.copy() else { continue }
                context.insert(copy)
                row.workout = nil
                row.entry = copy
            }
            for session in Array(workout.sessions) {
                guard let copy = entry.copy() else { continue }
                context.insert(copy)
                copy.sessionOnly = session
                for set in session.sets {
                    set.entry = copy
                    set.exercise = copy.exercise
                    set.workout = nil
                }
                session.workout = nil
                moved.append((entry.persistentModelID, copy, session))
            }
        }
        // The new entries need their permanent identifiers before set counts can refer to them.
        try context.save()
        for (from, to, session) in moved {
            guard let state = SessionActions.state(of: session, in: context) else { continue }
            let oldKey = StoredIdentifier.key(from)
            let newKey = StoredIdentifier.key(to.persistentModelID)
            for count in state.setCounts where count.entryKey == oldKey {
                count.entryKey = newKey
            }
        }
        // Nothing refers to the workouts now, so their cascade takes only the old entries.
        singles.forEach(context.delete)
        try context.save()
    }

    /// Names the exercise and workout of every set logged before version 8, from the entry and
    /// session it was logged in.
    private static func fillSetHistory(in context: ModelContext) throws {
        let fillable = FetchDescriptor<LoggedSet>(predicate: #Predicate { $0.exercise == nil && $0.entry?.exercise != nil })
        // Sets whose entry is gone can never be filled, so only those that can are fetched.
        for set in try context.fetch(fillable) {
            set.exercise = set.entry?.exercise
            set.workout = set.session?.workout
        }
        if context.hasChanges { try context.save() }
    }
}
