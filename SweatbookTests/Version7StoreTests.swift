import Foundation
import SwiftData
import Testing
@testable import Sweatbook

/// A store written at schema version 7 opens as version 8 the way the app opens its own, with
/// history moved onto each exercise and single exercises no longer stored as unsaved workouts.
/// The store is written with the frozen models in `SchemaV7Models.swift`, so this also fails if
/// they drift from what version 7 stored.
@MainActor
struct Version7StoreTests {
    private typealias V7 = SweatbookSchemaV7

    private let calendar = Calendar.current
    private var tomorrow: Date { calendar.startOfDay(for: .now.addingTimeInterval(86_400)) }

    /// Writes a version 7 store: a saved "Lower" workout done once, a run planned the version 7
    /// way (an unsaved workout of one exercise) that was done once, is planned tomorrow and is in
    /// progress with a changed set count, and an unsaved Coach workout of two exercises.
    private func writeVersion7Store() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "Sweatbook.store")
        let schema = Schema(versionedSchema: SweatbookSchemaV7.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
        let context = container.mainContext

        let cardio = V7.MuscleGroup(key: "cardio", name: "Cardio", regionRaw: MuscleRegion.conditioning.rawValue, sortOrder: 0)
        context.insert(cardio)
        let squat = exercise("back-squat", "Back Squat", tracking: .weightReps, in: context)
        let run = exercise("run", "Run", tracking: .distance, in: context)
        run.muscleGroup = cardio
        let lunge = exercise("walking-lunge", "Walking Lunge", tracking: .weightReps, in: context)

        let lower = workout("Lower", isSaved: true, entries: [squat], in: context)
        finishedSession(of: lower, daysAgo: 7, sets: [SetValue(weightKilograms: 100, reps: 5),
                                                      SetValue(weightKilograms: 100, reps: 5)], in: context)

        let single = workout("Run", isSaved: false, entries: [run], in: context)
        single.typeRaw = WorkoutType.cardio.rawValue
        single.entries.first?.targetSeconds = 1_800
        let row = V7.ScheduledWorkout(date: tomorrow, createdAt: .now)
        context.insert(row)
        row.workout = single
        finishedSession(of: single, daysAgo: 1, sets: [SetValue(seconds: 1_900, meters: 5_000)], in: context)
        let running = V7.WorkoutSession(startedAt: .now)
        context.insert(running)
        running.workout = single

        _ = workout("Quick legs", isSaved: false, entries: [squat, lunge], in: context)
        try context.save()

        let state = SessionState(sessionID: running.persistentModelID)
        context.insert(state)
        let count = try #require(single.entries.first.map { SessionSetCount(entryID: $0.persistentModelID, count: 3) })
        context.insert(count)
        count.state = state
        try context.save()
        return url
    }

    @Test func historyMovesOntoEachExercise() throws {
        let container = try Persistence.makeContainer(at: try writeVersion7Store())
        let context = container.mainContext

        let sets = try context.fetch(FetchDescriptor<LoggedSet>())
        #expect(sets.count == 3)
        #expect(sets.allSatisfy { $0.exercise != nil }, "Every set names its exercise")

        let squats = sets.filter { $0.exercise?.key == "back-squat" }
        #expect(squats.count == 2)
        #expect(squats.allSatisfy { $0.workout?.name == "Lower" }, "Sets done in a workout keep it as their context")

        let lower = try #require(try context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.name == "Lower" })).first)
        #expect(History.lastPerformance(for: lower.templateEntries[0])?.sets.map(\.reps) == [5, 5])
    }

    @Test func aSingleExerciseStopsBeingAWorkout() throws {
        let container = try Persistence.makeContainer(at: try writeVersion7Store())
        let context = container.mainContext

        let workouts = try context.fetch(FetchDescriptor<Workout>(sortBy: [SortDescriptor(\.name)]))
        #expect(workouts.map(\.name) == ["Lower", "Quick legs"], "The run is gone; the Coach workout of two stays")

        let runs = try context.fetch(FetchDescriptor<LoggedSet>()).filter { $0.exercise?.key == "run" }
        #expect(runs.count == 1)
        let run = try #require(runs.first)
        #expect(run.workout == nil)
        #expect(run.session?.workout == nil)
        #expect(run.session?.name == "Run")
        #expect(run.entry?.sessionOnly?.persistentModelID == run.session?.persistentModelID)
        #expect(run.value == SetValue(seconds: 1_900, meters: 5_000), "The numbers are unchanged")

        let rows = try context.fetch(FetchDescriptor<ScheduledWorkout>())
        #expect(rows.count == 1)
        let planned = try #require(rows.first?.entry)
        #expect(rows.first?.workout == nil)
        #expect(planned.targetSeconds == 1_800, "The plan keeps its targets")

        let tomorrowItems = Planner.items(on: tomorrow, workouts: workouts, scheduled: rows,
                                          sessions: try context.fetch(FetchDescriptor<WorkoutSession>()))
        #expect(tomorrowItems.map(\.name) == ["Run"])
        #expect(tomorrowItems.first?.type == .cardio)
        #expect(History.lastPerformance(for: planned)?.sets.first?.meters == 5_000, "Its history comes along")
    }

    @Test func aSessionInProgressKeepsItsSetCount() throws {
        let container = try Persistence.makeContainer(at: try writeVersion7Store())
        let context = container.mainContext

        let session = try #require(SessionActions.activeSession(in: context))
        let entry = try #require(session.singleEntry)
        let state = try #require(SessionActions.state(of: session, in: context))
        #expect(session.name == "Run")
        #expect(SessionProgress.plannedSets(of: entry, state: state) == 3)
    }

    @Test func openingAgainChangesNothing() throws {
        let url = try writeVersion7Store()
        let firstContainer = try Persistence.makeContainer(at: url)
        let first = firstContainer.mainContext
        let entries = try first.fetchCount(FetchDescriptor<WorkoutExercise>())
        let sessions = try first.fetchCount(FetchDescriptor<WorkoutSession>())

        let againContainer = try Persistence.makeContainer(at: url)
        let again = againContainer.mainContext
        #expect(try again.fetchCount(FetchDescriptor<WorkoutExercise>()) == entries)
        #expect(try again.fetchCount(FetchDescriptor<WorkoutSession>()) == sessions)
        #expect(try again.fetchCount(FetchDescriptor<Workout>()) == 2)
    }

    // MARK: Writing version 7

    private func exercise(_ key: String, _ name: String, tracking: TrackingType, in context: ModelContext) -> V7.Exercise {
        let exercise = V7.Exercise(key: key, name: name, equipmentKindRaw: EquipmentKind.other.rawValue,
                                   trackingRaw: tracking.rawValue, isCustom: false, createdAt: .now)
        context.insert(exercise)
        return exercise
    }

    private func workout(_ name: String, isSaved: Bool, entries: [V7.Exercise], in context: ModelContext) -> V7.Workout {
        let workout = V7.Workout(name: name, typeRaw: WorkoutType.strength.rawValue, isSaved: isSaved, createdAt: .now)
        context.insert(workout)
        for (position, exercise) in entries.enumerated() {
            let entry = V7.WorkoutExercise(position: position, targetSets: 3)
            context.insert(entry)
            entry.exercise = exercise
            entry.workout = workout
        }
        return workout
    }

    private func finishedSession(of workout: V7.Workout, daysAgo: Int, sets: [SetValue], in context: ModelContext) {
        let date = Date.now.addingTimeInterval(-Double(daysAgo) * 86_400)
        let session = V7.WorkoutSession(startedAt: date)
        context.insert(session)
        session.workout = workout
        session.endedAt = date.addingTimeInterval(1_800)
        for (index, value) in sets.enumerated() {
            let set = V7.LoggedSet(index: index, loggedAt: date)
            context.insert(set)
            set.session = session
            set.entry = workout.entries.first
            set.weightKilograms = value.weightKilograms
            set.reps = value.reps
            set.seconds = value.seconds
            set.meters = value.meters
        }
    }
}
