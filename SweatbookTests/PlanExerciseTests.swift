import Foundation
import SwiftData
import Testing
@testable import Sweatbook

/// Planning one exercise on its own (02 Plan › Add a single exercise): never a workout.
@MainActor
struct PlanExerciseTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// Monday 16 November 2026, noon UTC.
    private var day: Date { Date(timeIntervalSince1970: 1_794_830_400) }

    private func items(_ fixture: TrainingFixture, on date: Date) -> [PlanItem] {
        Planner.items(
            on: date,
            workouts: (try? fixture.context.fetch(FetchDescriptor<Workout>())) ?? [],
            scheduled: (try? fixture.context.fetch(FetchDescriptor<ScheduledWorkout>())) ?? [],
            sessions: (try? fixture.context.fetch(FetchDescriptor<WorkoutSession>())) ?? [],
            now: day,
            calendar: calendar
        )
    }

    @Test func aPlannedExerciseIsAPlanRowWithNoWorkout() throws {
        let fixture = try TrainingFixture()
        let run = Planner.plan(try fixture.exercise("run"), on: day, in: fixture.context, calendar: calendar)

        #expect(try fixture.context.fetchCount(FetchDescriptor<Workout>()) == 0, "No workout is made for it")
        #expect(run.workout == nil)
        #expect(run.plannedOn?.date == calendar.startOfDay(for: day))

        let planned = items(fixture, on: day)
        #expect(planned.map(\.name) == ["Run"])
        #expect(planned.first?.type == .cardio)
        #expect(planned.first?.subject.workout == nil)
    }

    @Test(arguments: [("run", WorkoutType.cardio), ("pigeon-stretch", .mobility), ("back-squat", .strength)])
    func theTypeComesFromTheMuscleGroup(key: String, type: WorkoutType) throws {
        let fixture = try TrainingFixture()
        let entry = Planner.plan(try fixture.exercise(key), on: day, in: fixture.context, calendar: calendar)
        #expect(SessionSubject.exercise(entry).type == type)
    }

    @Test func timedCardioIsOneContinuousEffort() throws {
        let fixture = try TrainingFixture()
        let entry = Planner.plan(try fixture.exercise("elliptical"), on: day, in: fixture.context, calendar: calendar)
        #expect(entry.targetSets == 1)
        #expect(entry.targetSeconds == Planner.singleCardioSeconds)
        #expect(entry.targetLabel(unit: .kilograms) == "1 × 30:00")
    }

    @Test func strengthKeepsItsUsualTargets() throws {
        let fixture = try TrainingFixture()
        let entry = Planner.plan(try fixture.exercise("back-squat"), on: day, in: fixture.context, calendar: calendar)
        #expect(entry.targetSets == 3)
        #expect(entry.targetReps == 10)
    }

    @Test func aSingleExerciseRowShowsItsTypeUntilDone() throws {
        let fixture = try TrainingFixture()
        Planner.plan(try fixture.exercise("run"), on: day, in: fixture.context, calendar: calendar)
        Planner.plan(try fixture.exercise("back-squat"), on: day, in: fixture.context, calendar: calendar)
        let lower = fixture.workout("Lower", entries: [try fixture.exercise("back-squat"), try fixture.exercise("run")])

        #expect(Set(items(fixture, on: day).map(\.summary)) == ["Cardio", "Strength"])
        #expect(lower.summary() == "Strength · 2 exercises")
    }

    // MARK: Doing it

    @Test func startingItMakesASessionOfItsOwnWithACopyOfTheTargets() throws {
        let fixture = try TrainingFixture()
        let squat = Planner.plan(try fixture.exercise("back-squat"), on: day, in: fixture.context, calendar: calendar)
        squat.targetReps = 5

        let session = SessionActions.start(.exercise(squat), in: fixture.context, at: day)
        let entry = try #require(session.singleEntry)

        #expect(session.workout == nil)
        #expect(session.name == "Back Squat")
        #expect(session.type == .strength)
        #expect(SessionProgress.entries(for: session).map(\.name) == ["Back Squat"])
        #expect(entry.persistentModelID != squat.persistentModelID, "The session has its own copy")
        #expect(entry.targetReps == 5)

        entry.targetReps = 8
        #expect(squat.targetReps == 5, "Changing it mid-session leaves the plan alone")
        #expect(session.isDoing(.exercise(squat)))
    }

    @Test func doneCardioShowsTheTimeCompleted() throws {
        let fixture = try TrainingFixture()
        let run = Planner.plan(try fixture.exercise("run"), on: day, in: fixture.context, calendar: calendar)
        let session = SessionActions.start(.exercise(run), in: fixture.context, at: day)
        let state = try #require(SessionActions.state(of: session, in: fixture.context))
        let entry = try #require(session.singleEntry)
        SessionActions.begin(state, at: day)

        SessionActions.recordEffort(of: entry, value: SetValue(meters: 5_000), in: session, state: state,
                                    at: day.addingTimeInterval(1_935))
        #expect(items(fixture, on: day).map(\.summary) == ["Cardio"], "Nothing until the session is finished")

        SessionActions.finish(session, at: day.addingTimeInterval(1_935))
        let done = items(fixture, on: day)
        #expect(done.map(\.summary) == ["Cardio · 32:15"])
        #expect(done.first?.state == .done, "The done session stands for the planned one")
    }

    @Test func doneStrengthShowsTheSetsLogged() throws {
        let fixture = try TrainingFixture()
        let squat = Planner.plan(try fixture.exercise("back-squat"), on: day, in: fixture.context, calendar: calendar)
        let session = SessionActions.start(.exercise(squat), in: fixture.context, at: day)
        let entry = try #require(session.singleEntry)
        SessionActions.finish(session, at: day)
        #expect(items(fixture, on: day).map(\.summary) == ["Strength"], "Nothing logged, nothing shown")

        for index in 0..<3 {
            fixture.context.insert(LoggedSet(session: session, entry: entry, index: index, weightKilograms: 60, reps: 10))
        }
        #expect(items(fixture, on: day).map(\.summary) == ["Strength · 3 sets"])
    }

    @Test func eachDoneSessionStandsForOnePlannedTheSameDay() throws {
        let fixture = try TrainingFixture()
        let morning = Planner.plan(try fixture.exercise("run"), on: day, in: fixture.context, calendar: calendar)
        Planner.plan(try fixture.exercise("run"), on: day, in: fixture.context, calendar: calendar)
        let session = SessionActions.start(.exercise(morning), in: fixture.context, at: day)
        SessionActions.finish(session, at: day.addingTimeInterval(1_800))

        #expect(items(fixture, on: day).map(\.state) == [.done, .today], "The second run is still to do")
    }

    @Test func onlyACardioExerciseOnItsOwnIsTimedWithoutSets() throws {
        let fixture = try TrainingFixture()
        for (key, isCardio) in [("run", true), ("back-squat", false), ("pigeon-stretch", false)] {
            let entry = Planner.plan(try fixture.exercise(key), on: day, in: fixture.context, calendar: calendar)
            let session = SessionActions.start(.exercise(entry), in: fixture.context, at: day)
            #expect(SessionProgress.isSingleCardio(session, entries: SessionProgress.entries(for: session)) == isCardio)
        }

        let run = Planner.plan(try fixture.exercise("run"), on: day, in: fixture.context, calendar: calendar)
        let session = SessionActions.start(.exercise(run), in: fixture.context, at: day)
        SessionActions.add(try fixture.exercise("walk"), to: session, in: fixture.context)
        #expect(SessionProgress.entries(for: session).map(\.name) == ["Run", "Walk"])
        #expect(!SessionProgress.isSingleCardio(session, entries: SessionProgress.entries(for: session)),
                "A second exercise brings sets back")
        #expect(try fixture.context.fetchCount(FetchDescriptor<Workout>()) == 0, "Adding one never makes a workout")
    }

    @Test func recordingAnEffortKeepsOneSetWithTheStopwatchTime() throws {
        let fixture = try TrainingFixture()
        let run = Planner.plan(try fixture.exercise("run"), on: day, in: fixture.context, calendar: calendar)
        let session = SessionActions.start(.exercise(run), in: fixture.context, at: day)
        let entry = try #require(session.singleEntry)
        let state = try #require(SessionActions.state(of: session, in: fixture.context))
        SessionActions.begin(state, at: day)
        SessionActions.pause(state, at: day.addingTimeInterval(600))

        SessionActions.recordEffort(of: entry, value: SetValue(seconds: 1, meters: 2_000), in: session, state: state)
        SessionActions.recordEffort(of: entry, value: SetValue(meters: 2_500), in: session, state: state)

        #expect(session.sets.count == 1, "Recording again replaces the effort")
        #expect(SessionProgress.effort(in: session) == SetValue(seconds: 600, meters: 2_500))
    }

    @Test func discardingItsSessionKeepsThePlannedExercise() throws {
        let fixture = try TrainingFixture()
        let run = Planner.plan(try fixture.exercise("run"), on: day, in: fixture.context, calendar: calendar)
        let session = SessionActions.start(.exercise(run), in: fixture.context, at: day)

        SessionActions.discard(session, in: fixture.context)

        #expect(try fixture.context.fetchCount(FetchDescriptor<WorkoutSession>()) == 0)
        #expect(items(fixture, on: day).map(\.name) == ["Run"], "Still on the plan")
        #expect(try fixture.context.fetchCount(FetchDescriptor<WorkoutExercise>()) == 1, "Only the plan's entry is left")
    }

    @Test func editingTargetsChangesThePlannedEntry() throws {
        let fixture = try TrainingFixture()
        let squat = Planner.plan(try fixture.exercise("back-squat"), on: day, in: fixture.context, calendar: calendar)
        var draft = try #require(WorkoutDraft.Entry.editing(squat))
        draft.sets = Array(repeating: SetTarget(reps: 5, weightKilograms: 100), count: 5)
        draft.note = " RPE 8 "

        draft.apply(to: squat)

        #expect(squat.setTargets.count == 5)
        #expect(squat.targetWeightKilograms == 100)
        #expect(squat.note == "RPE 8")
    }
}
