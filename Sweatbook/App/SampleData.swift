#if DEBUG
import Foundation
import SwiftData

/// Plausible sample data matching the canvas (DESIGN.md §10), for previews and UI tests only.
/// Compiled out of release builds.
enum SampleData {
    static func insert(into context: ModelContext, now: Date = .now, calendar: Calendar = .current) throws {
        let profile = try context.fetch(FetchDescriptor<UserProfile>()).first
        profile?.name = "Alex"
        profile?.goals = "Squat 225 lb by spring · 5K under 30 minutes · three days a week, under an hour each."

        let exercises = Dictionary(
            try context.fetch(FetchDescriptor<Exercise>()).map { ($0.key, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        func exercise(_ key: String) -> Exercise? { exercises[key] }

        // My gym
        for (name, category) in [
            ("Barbell + plates", EquipmentCategory.freeWeights), ("Dumbbells", .freeWeights),
            ("Hip adduction machine", .machines), ("Leg press", .machines), ("Cable station", .machines),
            ("Pull-up bar", .bodyweight), ("Flat bench", .benches),
        ] {
            context.insert(Equipment(name: name, category: category))
        }

        // Folders and workouts
        let gym = WorkoutFolder(name: "Gym days")
        let running = WorkoutFolder(name: "Running")
        context.insert(gym)
        context.insert(running)

        let created = calendar.date(byAdding: .day, value: -60, to: now) ?? now
        func workout(_ name: String, _ type: WorkoutType, folder: WorkoutFolder?, weekdays: [Int],
                     _ entries: [(String, Int, Int?, Double?, Int?, Double?)]) -> Workout {
            let workout = Workout(name: name, type: type, createdAt: created)
            workout.folder = folder
            workout.repeatWeekdays = weekdays
            context.insert(workout)
            for (position, spec) in entries.enumerated() {
                guard let exercise = exercise(spec.0) else { continue }
                let entry = WorkoutExercise(
                    exercise: exercise, position: position, targetSets: spec.1, targetReps: spec.2,
                    targetWeightKilograms: spec.3.map { pounds($0) }, targetSeconds: spec.4, targetMeters: spec.5.map { miles($0) }
                )
                entry.workout = workout
                context.insert(entry)
            }
            return workout
        }

        // Weights in pounds and distances in miles, matching the default units.
        let lower = workout("Lower body", .strength, folder: gym, weekdays: [7], [
            ("hip-thrust", 3, 10, 135, nil, nil), ("back-squat", 4, 5, 205, nil, nil),
            ("romanian-deadlift", 3, 8, 155, nil, nil), ("hip-adduction", 3, 12, 100, nil, nil),
            ("walking-lunge", 3, 12, 35, nil, nil), ("standing-calf-raise", 4, 15, 90, nil, nil),
        ])
        let upper = workout("Upper push", .strength, folder: gym, weekdays: [2], [
            ("barbell-bench-press", 4, 6, 175, nil, nil), ("overhead-press", 3, 8, 100, nil, nil),
            ("incline-dumbbell-press", 3, 10, 50, nil, nil), ("push-up", 3, 15, nil, nil, nil),
            ("triceps-pushdown", 3, 12, 55, nil, nil),
        ])
        _ = workout("Tempo run", .cardio, folder: running, weekdays: [3], [("run", 1, nil, nil, nil, 3)])
        _ = workout("Easy run", .cardio, folder: running, weekdays: [1], [("run", 1, nil, nil, nil, 5)])
        _ = workout("Mobility flow", .mobility, folder: nil, weekdays: [5], [
            ("worlds-greatest-stretch", 2, 6, nil, nil, nil), ("couch-stretch", 2, nil, nil, 60, nil),
            ("pigeon-stretch", 2, nil, nil, 60, nil), ("cat-cow", 2, 10, nil, nil, nil),
        ])

        // Lower body is also planned for today, so Home always has a workout to start.
        context.insert(ScheduledWorkout(workout: lower, date: calendar.startOfDay(for: now)))

        // History: Lower body a week ago (DESIGN.md §12 sample), Upper push five days ago.
        let lastWeek = calendar.date(byAdding: .day, value: -7, to: now) ?? now
        finish(lower, at: lastWeek, context: context, sets: [
            [(135, 10), (135, 10), (135, 12)],
            [(175, 8), (185, 5), (195, 5), (195, 5)],
            [(155, 8), (155, 8), (155, 6)],
            [(95, 12), (95, 12), (95, 12)],
            [(35, 12), (35, 12), (35, 12)],
            [(90, 15), (90, 15), (90, 14), (90, 12)],
        ])
        let fiveDaysAgo = calendar.date(byAdding: .day, value: -5, to: now) ?? now
        finish(upper, at: fiveDaysAgo, context: context, sets: [
            [(165, 6), (170, 6), (175, 6), (175, 5)],
            [(95, 8), (95, 8), (95, 7)],
        ])
        try context.save()
    }

    private static func finish(_ workout: Workout, at date: Date, context: ModelContext, sets: [[(Double, Int)]]) {
        let session = WorkoutSession(workout: workout, startedAt: date)
        context.insert(session)
        for (entry, entrySets) in zip(workout.templateEntries, sets) {
            for (index, set) in entrySets.enumerated() {
                context.insert(LoggedSet(
                    session: session, entry: entry, index: index, weightKilograms: pounds(set.0), reps: set.1, loggedAt: date
                ))
            }
        }
        session.endedAt = date.addingTimeInterval(52 * 60)
    }

    private static func pounds(_ value: Double) -> Double { WeightUnit.pounds.kilograms(fromDisplay: value) }
    private static func miles(_ value: Double) -> Double { WeightUnit.pounds.meters(fromDisplay: value) }

    /// An in-memory container with sample data, for previews.
    static func previewContainer() -> ModelContainer {
        do {
            let container = try Persistence.makeInMemoryContainer()
            try insert(into: container.mainContext)
            return container
        } catch {
            preconditionFailure("Preview store failed: \(error)")
        }
    }
}
#endif
