import Foundation
import SwiftData
import Testing
@testable import Sweatbook

struct StopwatchTests {
    private let start = Date(timeIntervalSinceReferenceDate: 1_000)

    @Test func countsOnlyWhileRunning() {
        var stopwatch = Stopwatch()
        #expect(!stopwatch.hasStarted)
        #expect(stopwatch.elapsed(at: start) == 0)

        stopwatch.start(at: start)
        #expect(stopwatch.elapsedSeconds(at: start.addingTimeInterval(65.9)) == 65)

        stopwatch.pause(at: start.addingTimeInterval(90))
        #expect(stopwatch.elapsed(at: start.addingTimeInterval(500)) == 90)
        #expect(stopwatch.hasStarted && !stopwatch.isRunning)

        stopwatch.start(at: start.addingTimeInterval(600))
        #expect(stopwatch.elapsed(at: start.addingTimeInterval(630)) == 120)
    }

    @Test func repeatedStartOrPauseChangesNothing() {
        var stopwatch = Stopwatch()
        stopwatch.start(at: start)
        stopwatch.start(at: start.addingTimeInterval(30))
        #expect(stopwatch.elapsed(at: start.addingTimeInterval(60)) == 60)

        stopwatch.pause(at: start.addingTimeInterval(60))
        stopwatch.pause(at: start.addingTimeInterval(90))
        #expect(stopwatch.elapsed(at: start.addingTimeInterval(120)) == 60)
    }

    @Test func typedTimeReplacesTheElapsedTime() {
        var stopwatch = Stopwatch()
        stopwatch.setElapsed(600, at: start)
        #expect(stopwatch.hasStarted && !stopwatch.isRunning)
        #expect(stopwatch.elapsed(at: start.addingTimeInterval(60)) == 600)

        stopwatch.start(at: start.addingTimeInterval(100))
        stopwatch.setElapsed(300, at: start.addingTimeInterval(200))
        #expect(stopwatch.isRunning)
        #expect(stopwatch.elapsed(at: start.addingTimeInterval(230)) == 330)
    }

    @Test func clockGoesBackwardsWithoutNegativeTime() {
        var stopwatch = Stopwatch()
        stopwatch.start(at: start)
        #expect(stopwatch.elapsed(at: start.addingTimeInterval(-30)) == 0)
    }

    @Test func formatsMinutesThenHours() {
        let underAnHour = Duration.seconds(754).formatted(.time(pattern: .minuteSecond(padMinuteToLength: 2)))
        let overAnHour = Duration.seconds(3_723).formatted(.time(pattern: .hourMinuteSecond))
        #expect(Format.stopwatch(seconds: 754) == underAnHour)
        #expect(Format.stopwatch(seconds: 3_723) == overAnHour)
    }
}

@MainActor
struct SessionSetCountTests {
    @Test func addAndRemoveSetChangeThisSessionOnly() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [try fixture.exercise("back-squat")])
        let session = SessionActions.start(lower, in: fixture.context)
        let state = try #require(SessionActions.state(of: session, in: fixture.context))
        let entry = lower.templateEntries[0]
        #expect(SessionProgress.rowCount(of: entry, in: session, state: state) == 3)

        SessionActions.setPlannedSets(2, of: entry, in: state)

        #expect(SessionProgress.rowCount(of: entry, in: session, state: state) == 2)
        #expect(entry.targetSets == 3, "The workout's target is untouched")
        let next = SessionActions.start(lower, in: fixture.context)
        let nextState = SessionActions.state(of: next, in: fixture.context)
        #expect(SessionProgress.rowCount(of: entry, in: next, state: nextState) == 3)
    }

    @Test func removingAllUpcomingSetsCompletesTheExercise() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [try fixture.exercise("back-squat")])
        let session = SessionActions.start(lower, in: fixture.context)
        let state = try #require(SessionActions.state(of: session, in: fixture.context))
        let entry = lower.templateEntries[0]
        fixture.log(session, entry: entry, weight: 80, reps: 5)
        fixture.log(session, entry: entry, weight: 80, reps: 5)
        #expect(!SessionProgress.isComplete(entry, in: session, state: state))
        #expect(SessionProgress.canRemoveSet(of: entry, in: session, state: state))

        SessionActions.setPlannedSets(2, of: entry, in: state)

        #expect(SessionProgress.isComplete(entry, in: session, state: state))
        #expect(!SessionProgress.canRemoveSet(of: entry, in: session, state: state),
                "Logged sets are deleted, not removed")
    }

    @Test func oneSetAlwaysStays() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [try fixture.exercise("back-squat")])
        let session = SessionActions.start(lower, in: fixture.context)
        let state = try #require(SessionActions.state(of: session, in: fixture.context))
        let entry = lower.templateEntries[0]

        SessionActions.setPlannedSets(1, of: entry, in: state)

        #expect(!SessionProgress.canRemoveSet(of: entry, in: session, state: state))
    }

    @Test func rowsNeverHideLoggedSets() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [try fixture.exercise("back-squat")])
        let session = SessionActions.start(lower, in: fixture.context)
        let state = try #require(SessionActions.state(of: session, in: fixture.context))
        let entry = lower.templateEntries[0]
        for _ in 0..<3 { fixture.log(session, entry: entry, weight: 80, reps: 5) }

        SessionActions.setPlannedSets(1, of: entry, in: state)

        #expect(SessionProgress.rowCount(of: entry, in: session, state: state) == 3)
    }

    @Test func deletingASetRenumbersTheRest() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [try fixture.exercise("back-squat")])
        let session = SessionActions.start(lower, in: fixture.context)
        let entry = lower.templateEntries[0]
        for reps in [8, 6, 5] { fixture.log(session, entry: entry, weight: 80, reps: reps) }

        SessionActions.deleteSet(SessionProgress.sets(of: entry, in: session)[0], in: fixture.context)

        let remaining = SessionProgress.sets(of: entry, in: session)
        #expect(remaining.map(\.index) == [0, 1])
        #expect(remaining.map(\.reps) == [6, 5])
    }
}

@MainActor
struct SessionReorderTests {
    private func names(_ session: WorkoutSession) -> [String] { SessionProgress.entries(for: session).map(\.name) }

    @Test func movingKeepsTheCurrentExerciseAndSavesTheOrderToTheWorkout() throws {
        let fixture = try TrainingFixture()
        let workout = fixture.workout("Push", entries: [
            try fixture.exercise("back-squat"), try fixture.exercise("barbell-bench-press"), try fixture.exercise("barbell-row"),
        ])
        let session = SessionActions.start(workout, in: fixture.context)
        let entries = SessionProgress.entries(for: session)
        session.currentPosition = 1

        SessionActions.move([entries[2].persistentModelID], before: entries[0].persistentModelID, in: session)

        #expect(names(session) == ["Barbell Row", "Back Squat", "Bench Press"])
        #expect(session.currentPosition == 2, "Bench press is still the one being logged")
        let next = SessionActions.start(workout, in: fixture.context)
        #expect(names(next) == names(session), "The workout keeps the new order")
    }

    @Test func movingToTheEndAndOntoItselfChangesNothingElse() throws {
        let fixture = try TrainingFixture()
        let workout = fixture.workout("Push", entries: [try fixture.exercise("back-squat"), try fixture.exercise("barbell-row")])
        let session = SessionActions.start(workout, in: fixture.context)
        let first = SessionProgress.entries(for: session)[0]

        SessionActions.move([first.persistentModelID], before: first.persistentModelID, in: session)
        #expect(names(session) == ["Back Squat", "Barbell Row"])

        SessionActions.move([first.persistentModelID], before: nil, in: session)
        #expect(names(session) == ["Barbell Row", "Back Squat"])
    }

    @Test func droppingIntoASupersetSplitsIt() throws {
        let fixture = try TrainingFixture()
        let workout = fixture.workout("Push", entries: [
            try fixture.exercise("back-squat"), try fixture.exercise("barbell-bench-press"), try fixture.exercise("barbell-row"),
        ])
        let session = SessionActions.start(workout, in: fixture.context)
        let entries = SessionProgress.entries(for: session)
        entries[0].groupKey = "A"
        entries[1].groupKey = "A"

        SessionActions.move([entries[2].persistentModelID], before: entries[1].persistentModelID, in: session)

        #expect(names(session) == ["Back Squat", "Barbell Row", "Bench Press"])
        #expect(SessionProgress.entries(for: session).allSatisfy { $0.groupKey == nil }, "Neither side is left with a partner")
    }
}

@MainActor
struct SessionTimerTests {
    @Test func restStepsStayInRange() {
        #expect(SessionProgress.adjustedRest(90, by: 1) == 105)
        #expect(SessionProgress.adjustedRest(0, by: 1) == 15, "A No rest exercise steps up to the shortest rest")
        #expect(SessionProgress.adjustedRest(15, by: -1) == 0, "The shortest rest steps down to No rest")
        #expect(SessionProgress.adjustedRest(0, by: -1) == 0)
        #expect(SessionProgress.adjustedRest(600, by: 1) == 600)
    }

    @Test func manualRestUsesTheChosenLengthAndCancels() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [try fixture.exercise("back-squat")])
        let session = SessionActions.start(lower, in: fixture.context)
        let state = try #require(SessionActions.state(of: session, in: fixture.context))
        let now = Date(timeIntervalSinceReferenceDate: 5_000)

        SessionActions.setRestLength(45, in: state)
        SessionActions.startRest(session, state: state, seconds: state.restSeconds ?? 0, at: now)
        #expect(session.restEndsAt == now.addingTimeInterval(45))
        #expect(state.runningRestSeconds == 45)

        SessionActions.cancelRest(session)
        #expect(session.restEndsAt == nil)
    }

    @Test func finishingStopsTheStopwatch() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [try fixture.exercise("back-squat")])
        let session = SessionActions.start(lower, in: fixture.context)
        let state = try #require(SessionActions.state(of: session, in: fixture.context))
        let begun = Date(timeIntervalSinceReferenceDate: 10_000)

        SessionActions.begin(state, at: begun)
        SessionActions.finish(session, at: begun.addingTimeInterval(1_800))

        #expect(!state.stopwatch.isRunning)
        #expect(state.stopwatch.elapsed(at: begun.addingTimeInterval(9_999)) == 1_800)
    }

    @Test func discardingOrDeletingRemovesLiveState() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [try fixture.exercise("back-squat")])
        let discarded = SessionActions.start(lower, in: fixture.context)
        let kept = SessionActions.start(lower, in: fixture.context)
        let state = try #require(SessionActions.state(of: kept, in: fixture.context))
        SessionActions.setPlannedSets(4, of: lower.templateEntries[0], in: state)

        SessionActions.discard(discarded, in: fixture.context)
        #expect(try fixture.context.fetchCount(FetchDescriptor<SessionState>()) == 1)

        SessionActions.deletePermanently(lower, in: fixture.context)
        #expect(try fixture.context.fetchCount(FetchDescriptor<SessionState>()) == 0)
        #expect(try fixture.context.fetchCount(FetchDescriptor<SessionSetCount>()) == 0)
    }

    @Test func sessionsStartedBeforeLiveStateGetItOnOpen() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [try fixture.exercise("back-squat")])
        let session = fixture.startSession(lower)
        #expect(SessionActions.state(of: session, in: fixture.context) == nil)

        let state = SessionActions.prepareState(for: session, in: fixture.context)

        #expect(SessionActions.prepareState(for: session, in: fixture.context) === state)
        #expect(!state.stopwatch.hasStarted)
    }
}

@MainActor
struct LiveStateMigrationTests {
    /// A version 3 store with a session in progress opens as version 4 with the session intact.
    @Test func version3StoreOpensWithSessionsIntact() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Sweatbook.store")

        do {
            let schema = Schema(versionedSchema: SweatbookSchemaV3.self)
            let configuration = ModelConfiguration(schema: schema, url: url)
            let container = try ModelContainer(for: schema, configurations: configuration)
            let workout = SweatbookSchemaV6.Workout(name: "Lower body", typeRaw: WorkoutType.strength.rawValue, isSaved: true, createdAt: .now)
            container.mainContext.insert(workout)
            let session = SweatbookSchemaV6.WorkoutSession(startedAt: .now)
            container.mainContext.insert(session)
            session.workout = workout
            try container.mainContext.save()
        }

        let schema = Schema(versionedSchema: SweatbookSchemaV9.self)
        let container = try ModelContainer(
            for: schema,
            migrationPlan: SweatbookMigrationPlan.self,
            configurations: ModelConfiguration(schema: schema, url: url)
        )
        let context = container.mainContext
        let session = try #require(SessionActions.activeSession(in: context))
        #expect(session.workout?.name == "Lower body")

        let state = SessionActions.prepareState(for: session, in: context)
        SessionActions.begin(state)
        #expect(SessionActions.state(of: session, in: context)?.stopwatch.isRunning == true)
    }

    /// State is found by stored identifier, so it must still match after the app relaunches.
    @Test func liveStateIsFoundAfterReopeningTheStore() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Sweatbook.store")
        let schema = Schema(versionedSchema: SweatbookSchemaV9.self)
        let begun = Date(timeIntervalSinceReferenceDate: 20_000)

        do {
            let configuration = ModelConfiguration(schema: schema, url: url)
            let container = try ModelContainer(for: schema, configurations: configuration)
            let context = container.mainContext
            let workout = Workout(name: "Lower body", type: .strength)
            context.insert(workout)
            let squat = Exercise(name: "Back Squat", muscleGroup: nil, equipmentKind: .barbell, tracking: .weightReps)
            context.insert(squat)
            let entry = WorkoutExercise(exercise: squat, position: 0)
            entry.workout = workout
            context.insert(entry)
            let session = SessionActions.start(workout, in: context)
            let state = try #require(SessionActions.state(of: session, in: context))
            SessionActions.begin(state, at: begun)
            SessionActions.setPlannedSets(5, of: entry, in: state)
        }

        let container = try ModelContainer(for: schema, migrationPlan: SweatbookMigrationPlan.self,
                                           configurations: ModelConfiguration(schema: schema, url: url))
        let context = container.mainContext
        let session = try #require(SessionActions.activeSession(in: context))
        let state = try #require(SessionActions.state(of: session, in: context))
        let entry = try #require(session.workout?.templateEntries.first)
        #expect(state.stopwatch.runningSince == begun)
        #expect(SessionProgress.plannedSets(of: entry, state: state) == 5)
    }

    /// A relationship from the live-state models to a model every version shares made versions 3
    /// and 4 identical to Core Data and crashed migration; they may only point at each other.
    @Test func liveStateModelsOnlyRelateToEachOther() {
        let schema = Schema(versionedSchema: SweatbookSchemaV9.self)
        let own: Set = ["SessionState", "SessionSetCount"]
        for entity in schema.entities where own.contains(entity.name) {
            for relationship in entity.relationships {
                #expect(own.contains(relationship.destination), "\(entity.name).\(relationship.name)")
            }
        }
    }
}
