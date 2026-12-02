import Foundation
import SwiftData
import Testing
@testable import Sweatbook

@MainActor
struct SeedingTests {
    @Test func seedsEveryGroupExerciseAndOneProfile() throws {
        let container = try Persistence.makeInMemoryContainer()
        let context = container.mainContext

        #expect(try context.fetchCount(FetchDescriptor<MuscleGroup>()) == LibrarySeed.groups.count)
        #expect(try context.fetchCount(FetchDescriptor<Exercise>()) == LibrarySeed.exercises.count)
        #expect(try context.fetchCount(FetchDescriptor<UserProfile>()) == 1)
        #expect(try context.fetch(FetchDescriptor<UserProfile>()).first?.unit == .pounds)
    }

    @Test func seedingAgainAddsNothingAndKeepsEdits() throws {
        let container = try Persistence.makeInMemoryContainer()
        let context = container.mainContext
        let squat = try #require(try context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.key == "back-squat" })).first)
        squat.name = "High-Bar Squat"

        try Seeder.seed(context)

        #expect(try context.fetchCount(FetchDescriptor<Exercise>()) == LibrarySeed.exercises.count)
        #expect(try context.fetchCount(FetchDescriptor<MuscleGroup>()) == LibrarySeed.groups.count)
        #expect(squat.name == "High-Bar Squat")
    }

    @Test func seedKeysAreUniqueAndEveryExerciseHasAKnownGroup() {
        let keys = LibrarySeed.exercises.map(\.key)
        #expect(Set(keys).count == keys.count)
        let groupKeys = Set(LibrarySeed.groups.map(\.key))
        #expect(LibrarySeed.exercises.allSatisfy { groupKeys.contains($0.group) })
        // Every group has something to pick.
        #expect(groupKeys.allSatisfy { key in LibrarySeed.exercises.contains { $0.group == key } })
    }
}

@MainActor
struct HistoryTests {
    @Test func sameExerciseInTwoWorkoutsKeepsSeparateHistory() throws {
        let fixture = try TrainingFixture()
        let curl = try fixture.exercise("machine-bicep-curl")
        let push = fixture.workout("Push", entries: [curl])
        let pull = fixture.workout("Pull", entries: [curl])

        fixture.finishSession(push, daysAgo: 7, sets: [(30, 10), (30, 9)])
        fixture.finishSession(pull, daysAgo: 3, sets: [(25, 12)])

        let pushLast = try #require(History.lastPerformance(for: push.templateEntries[0]))
        let pullLast = try #require(History.lastPerformance(for: pull.templateEntries[0]))
        #expect(pushLast.sets.map(\.reps) == [10, 9])
        #expect(pullLast.sets.map(\.reps) == [12])
    }

    @Test func lastPerformanceIsTheMostRecentFinishedSessionOnly() throws {
        let fixture = try TrainingFixture()
        let squat = try fixture.exercise("back-squat")
        let lower = fixture.workout("Lower", entries: [squat])

        fixture.finishSession(lower, daysAgo: 14, sets: [(80, 8)])
        fixture.finishSession(lower, daysAgo: 7, sets: [(85, 5), (87.5, 5)])
        let live = fixture.startSession(lower)
        fixture.log(live, entry: lower.templateEntries[0], weight: 90, reps: 5)

        let last = try #require(History.lastPerformance(for: lower.templateEntries[0], excluding: live))
        #expect(last.sets.map(\.weightKilograms) == [85, 87.5])
    }

    @Test func noHistoryForAFirstTimeExercise() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [try fixture.exercise("leg-press")])
        #expect(History.lastPerformance(for: lower.templateEntries[0]) == nil)
    }

    @Test func templateSkipsRemovedAndSessionOnlyEntries() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [try fixture.exercise("back-squat"), try fixture.exercise("leg-press")])
        lower.templateEntries[1].isRemoved = true
        let session = fixture.startSession(lower)
        let extra = WorkoutExercise(exercise: try fixture.exercise("plank"), position: 5)
        extra.workout = lower
        extra.sessionOnly = session
        fixture.context.insert(extra)

        #expect(lower.templateEntries.map(\.name) == ["Back Squat"])
    }

    // MARK: One history per exercise

    @Test func everySetNamesItsExerciseAndTheWorkoutItWasDoneIn() throws {
        let fixture = try TrainingFixture()
        let squat = try fixture.exercise("back-squat")
        let lower = fixture.workout("Lower", entries: [squat])
        let inWorkout = fixture.finishSession(lower, daysAgo: 2, sets: [(100, 5)])
        let alone = fixture.finishSingle(squat, daysAgo: 1, sets: [(90, 8)])

        #expect(inWorkout.sets.first?.exercise?.persistentModelID == squat.persistentModelID)
        #expect(inWorkout.sets.first?.workout?.persistentModelID == lower.persistentModelID)
        #expect(alone.sets.first?.exercise?.persistentModelID == squat.persistentModelID)
        #expect(alone.sets.first?.workout == nil)
        #expect(squat.loggedSets.count == 2, "One history holds both")
    }

    @Test func aWorkoutSeesItsOwnHistoryAndASingleExerciseSeesItAll() throws {
        let fixture = try TrainingFixture()
        let squat = try fixture.exercise("back-squat")
        let lower = fixture.workout("Lower", entries: [squat])
        fixture.finishSession(lower, daysAgo: 7, sets: [(100, 5)])
        fixture.finishSingle(squat, daysAgo: 3, sets: [(90, 8), (90, 8)])
        let planned = Planner.plan(squat, on: .now, in: fixture.context)

        #expect(History.lastPerformance(for: lower.templateEntries[0])?.sets.map(\.weightKilograms) == [100],
                "The workout ignores the squats done on their own")
        #expect(History.lastPerformance(for: planned)?.sets.map(\.reps) == [8, 8], "The latest anywhere")
        #expect(History.sets(for: planned).count == 3)
    }

    @Test func aSessionOnlyExerciseInAWorkoutCountsAsThatWorkouts() throws {
        let fixture = try TrainingFixture()
        let plank = try fixture.exercise("plank")
        let lower = fixture.workout("Lower", entries: [try fixture.exercise("back-squat")])
        let session = fixture.startSession(lower)
        let extra = WorkoutExercise(exercise: plank, position: 1)
        extra.workout = lower
        extra.sessionOnly = session
        fixture.context.insert(extra)
        fixture.log(session, entry: extra, weight: 0, reps: 1)

        #expect(session.sets.first?.workout?.persistentModelID == lower.persistentModelID)
    }

    @Test func aPersonalBestBeatsEverySetOfTheExerciseAnywhere() throws {
        let fixture = try TrainingFixture()
        let squat = try fixture.exercise("back-squat")
        let lower = fixture.workout("Lower", entries: [squat])
        let legs = fixture.workout("Legs", entries: [squat])
        fixture.finishSession(lower, daysAgo: 7, sets: [(100, 5)])
        fixture.finishSingle(squat, daysAgo: 3, sets: [(110, 5)])

        let entry = legs.templateEntries[0]
        #expect(!SessionProgress.isPersonalBest(SetValue(weightKilograms: 105, reps: 5), for: entry))
        #expect(SessionProgress.isPersonalBest(SetValue(weightKilograms: 112.5, reps: 5), for: entry))
    }
}

@MainActor
struct PlannerTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        calendar.firstWeekday = 2
        return calendar
    }

    /// Saturday 14 November 2026, noon UTC.
    private var now: Date { Date(timeIntervalSince1970: 1_794_657_600) }

    @Test func repeatingAndOneOffWorkoutsAppearOnTheirDays() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [], createdDaysAgo: 30)
        lower.repeatWeekdays = [7]  // Saturday
        let run = fixture.workout("Run", entries: [], createdDaysAgo: 30)
        let monday = try #require(calendar.date(byAdding: .day, value: 2, to: now))
        fixture.context.insert(ScheduledWorkout(workout: run, date: calendar.startOfDay(for: monday)))

        let today = items(fixture, on: now)
        let mondayItems = items(fixture, on: monday)

        #expect(today.map(\.name) == ["Lower"])
        #expect(today.first?.state == .today)
        #expect(mondayItems.map(\.name) == ["Run"])
        #expect(mondayItems.first?.state == .planned)
    }

    @Test func finishingAPlannedWorkoutMarksItDoneOnce() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [], createdDaysAgo: 30)
        lower.repeatWeekdays = [7]
        let session = fixture.startSession(lower, at: now)
        session.endedAt = now

        let today = items(fixture, on: now)
        #expect(today.count == 1)
        #expect(today.first?.state == .done)
    }

    @Test func missedDaysAreSkippedAndRepeatsStartWhenCreated() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [])
        lower.createdAt = try #require(calendar.date(byAdding: .day, value: -10, to: now))
        lower.repeatWeekdays = [7]
        let lastSaturday = try #require(calendar.date(byAdding: .day, value: -7, to: now))
        let twoSaturdaysAgo = try #require(calendar.date(byAdding: .day, value: -14, to: now))

        #expect(items(fixture, on: lastSaturday).first?.state == .skipped)
        #expect(items(fixture, on: twoSaturdaysAgo).isEmpty)
    }

    /// Plan opens on the week a workout was just planned for, counted from the week of `now`.
    @Test(arguments: [(-5, 0), (-6, -1), (1, 0), (2, 1), (8, 1), (9, 2), (-7, -1), (30, 5)])
    func weekOffsetCountsWeekStarts(daysFromNow: Int, expected: Int) throws {
        let date = try #require(calendar.date(byAdding: .day, value: daysFromNow, to: now))
        #expect(Planner.weekOffset(of: date, from: now, calendar: calendar) == expected)
    }

    private func items(_ fixture: TrainingFixture, on date: Date) -> [PlanItem] {
        Planner.items(
            on: date,
            workouts: (try? fixture.context.fetch(FetchDescriptor<Workout>())) ?? [],
            scheduled: (try? fixture.context.fetch(FetchDescriptor<ScheduledWorkout>())) ?? [],
            sessions: (try? fixture.context.fetch(FetchDescriptor<WorkoutSession>())) ?? [],
            now: now,
            calendar: calendar
        )
    }
}

struct UnitTests {
    @Test func poundsRoundTripThroughKilograms() {
        let kilograms = WeightUnit.pounds.kilograms(fromDisplay: 135)
        #expect(WeightUnit.pounds.displayWeight(fromKilograms: kilograms) == 135)
        #expect(Format.weight(kilograms: kilograms, unit: .pounds) == "135 lb")
        #expect(Format.weight(kilograms: 87.5, unit: .kilograms) == "87.5 kg")
    }

    @Test func oneStepSurvivesStorageInKilograms() {
        #expect(WeightUnit.pounds.weightStep == 2.5)
        #expect(WeightUnit.kilograms.weightStep == 0.5)
        for unit in WeightUnit.allCases {
            var display = 100.0
            for _ in 0..<7 {
                display = unit.displayWeight(fromKilograms: unit.kilograms(fromDisplay: display + unit.weightStep))
            }
            #expect(display == 100 + 7 * unit.weightStep, "\(unit.symbol) steps don't drift")
        }
    }

    @Test func distanceFollowsTheUnitSystem() {
        #expect(Format.distance(meters: 5000, unit: .kilograms) == "5 km")
        #expect(Format.distance(meters: 1609.344, unit: .pounds) == "1 mi")
    }

    @Test func clockPadsMinutes() {
        #expect(Format.clock(seconds: 90) == "01:30")
        #expect(Format.clock(seconds: 120) == "02:00")
    }

    @Test func zeroRestReadsAsNoRest() {
        #expect(Format.rest(seconds: 0) == "No rest")
        #expect(Format.rest(seconds: 90) == "01:30")
        #expect(RestOptions.seconds.first == 0)
    }

    @Test func setTrendFollowsTheLastTimeRule() {
        let last = SetValue(weightKilograms: 85, reps: 5)
        #expect(SetValue(weightKilograms: 87.5, reps: 3).trend(against: last, tracking: .weightReps) == .more)
        #expect(SetValue(weightKilograms: 85, reps: 5).trend(against: last, tracking: .weightReps) == .same)
        #expect(SetValue(weightKilograms: 85, reps: 4).trend(against: last, tracking: .weightReps) == .less)
        #expect(SetValue(seconds: 60).trend(against: SetValue(seconds: 45), tracking: .time) == .more)
    }
}

// MARK: - Fixture

@MainActor
struct TrainingFixture {
    /// Held so the in-memory store outlives the test; a context alone doesn't keep it alive.
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Persistence.makeInMemoryContainer()
    }

    func exercise(_ key: String) throws -> Exercise {
        try #require(try context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.key == key })).first)
    }

    func workout(_ name: String, entries: [Exercise], createdDaysAgo: Int = 0) -> Workout {
        let workout = Workout(name: name, type: .strength, createdAt: .now.addingTimeInterval(-Double(createdDaysAgo) * 86_400))
        context.insert(workout)
        for (position, exercise) in entries.enumerated() {
            let entry = WorkoutExercise(exercise: exercise, position: position)
            entry.workout = workout
            context.insert(entry)
        }
        return workout
    }

    func startSession(_ workout: Workout, at date: Date = .now) -> WorkoutSession {
        let session = WorkoutSession(workout: workout, startedAt: date)
        context.insert(session)
        return session
    }

    func log(_ session: WorkoutSession, entry: WorkoutExercise, weight: Double, reps: Int) {
        let index = session.sets.filter { $0.entry?.persistentModelID == entry.persistentModelID }.count
        context.insert(LoggedSet(session: session, entry: entry, index: index, weightKilograms: weight, reps: reps))
    }

    @discardableResult
    func finishSession(_ workout: Workout, daysAgo: Int, sets: [(Double, Int)]) -> WorkoutSession {
        let date = Date.now.addingTimeInterval(-Double(daysAgo) * 86_400)
        let session = startSession(workout, at: date)
        for (weight, reps) in sets {
            log(session, entry: workout.templateEntries[0], weight: weight, reps: reps)
        }
        session.endedAt = date.addingTimeInterval(3600)
        return session
    }

    /// A finished session of `exercise` done on its own, not in a workout.
    @discardableResult
    func finishSingle(_ exercise: Exercise, daysAgo: Int, sets: [(Double, Int)]) -> WorkoutSession {
        let date = Date.now.addingTimeInterval(-Double(daysAgo) * 86_400)
        let entry = WorkoutExercise.defaults(for: exercise, position: 0)
        context.insert(entry)
        let session = SessionActions.start(.exercise(entry), in: context, at: date)
        context.delete(entry)
        for (weight, reps) in sets {
            if let single = session.singleEntry { log(session, entry: single, weight: weight, reps: reps) }
        }
        session.endedAt = date.addingTimeInterval(3600)
        return session
    }
}

// MARK: - Deleting workouts

@MainActor
struct DeleteWorkoutTests {
    @Test func archivingKeepsSessionsAndSets() throws {
        let fixture = try TrainingFixture()
        let push = fixture.workout("Push", entries: [try fixture.exercise("back-squat")])
        fixture.finishSession(push, daysAgo: 2, sets: [(100, 5)])

        SessionActions.archive(push, in: fixture.context)

        #expect(push.isArchived)
        #expect(try fixture.context.fetchCount(FetchDescriptor<WorkoutSession>()) == 1)
        #expect(try fixture.context.fetchCount(FetchDescriptor<LoggedSet>()) == 1)
    }

    @Test func deletingPermanentlyErasesHistoryButKeepsExercises() throws {
        let fixture = try TrainingFixture()
        let squat = try fixture.exercise("back-squat")
        let push = fixture.workout("Push", entries: [squat])
        let pull = fixture.workout("Pull", entries: [squat])
        fixture.finishSession(push, daysAgo: 2, sets: [(100, 5), (100, 5)])
        fixture.finishSession(pull, daysAgo: 1, sets: [(80, 8)])
        fixture.context.insert(ScheduledWorkout(workout: push, date: .now))
        let exerciseCount = try fixture.context.fetchCount(FetchDescriptor<Exercise>())

        SessionActions.deletePermanently(push, in: fixture.context)

        let workouts = try fixture.context.fetch(FetchDescriptor<Workout>())
        #expect(workouts.map(\.name) == ["Pull"])
        #expect(try fixture.context.fetchCount(FetchDescriptor<WorkoutSession>()) == 1)
        #expect(try fixture.context.fetchCount(FetchDescriptor<LoggedSet>()) == 1)
        #expect(try fixture.context.fetchCount(FetchDescriptor<ScheduledWorkout>()) == 0)
        #expect(try fixture.context.fetchCount(FetchDescriptor<Exercise>()) == exerciseCount)
    }
}
