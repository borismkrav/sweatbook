import Foundation
import SwiftData
import Testing
@testable import Sweatbook

@MainActor
struct HomeTests {
    @Test func workoutSummaryAndScheme() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower body", entries: [try fixture.exercise("hip-thrust"), try fixture.exercise("back-squat")])
        lower.templateEntries[1].targetSets = 4
        lower.templateEntries[1].targetReps = 5

        #expect(lower.exerciseCountLabel == "2 exercises")
        #expect(lower.summary() == "Strength · 2 exercises", "Same line on Home, Plan and Workouts")
        #expect(lower.templateEntries[0].scheme(unit: .pounds) == "3 × 10")
        #expect(lower.templateEntries[1].scheme(unit: .pounds, spaced: false) == "4×5")
    }

    @Test func planSummaryEndsWithTheFolder() throws {
        let fixture = try TrainingFixture()
        let upper = fixture.workout("Upper push", entries: [try fixture.exercise("hip-thrust"), try fixture.exercise("back-squat")])
        #expect(upper.folderName == nil, "No folder adds nothing")
        #expect(Summary.withFolder(upper.summary(), folder: upper.folder) == "Strength · 2 exercises")

        let folder = WorkoutFolder(name: "Gym days")
        fixture.context.insert(folder)
        upper.folder = folder
        #expect(upper.folderName == "Gym days", "The Plan a workout sheet shows it on its own line")
        #expect(Summary.withFolder(upper.summary(), folder: upper.folder) == "Strength · 2 exercises · Gym days")
        #expect(upper.summary() == "Strength · 2 exercises", "Other screens keep the plain line")

        folder.name = ""
        #expect(upper.folderName == nil, "An unnamed folder adds nothing")
    }

    @Test func exerciseCountIsSingularForOne() throws {
        let fixture = try TrainingFixture()
        let single = fixture.workout("Squat day", entries: [try fixture.exercise("back-squat")])
        #expect(single.exerciseCountLabel == "1 exercise")
    }

    @Test func finishedSessionTimeComesFromTheStopwatch() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower body", entries: [try fixture.exercise("back-squat")])
        let start = Date.now.addingTimeInterval(-3_600)
        let session = SessionActions.start(lower, in: fixture.context, at: start)
        let state = try #require(SessionActions.state(of: session, in: fixture.context))
        SessionActions.begin(state, at: start)
        SessionActions.pause(state, at: start.addingTimeInterval(600))
        SessionActions.finish(session, at: start.addingTimeInterval(1_800))
        #expect(SessionProgress.finishedSeconds(of: session, state: state) == 600, "Paused time doesn't count")
    }

    @Test func finishedSessionTimeFallsBackToStartAndEnd() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower body", entries: [try fixture.exercise("back-squat")])
        let session = fixture.startSession(lower, at: .now.addingTimeInterval(-3_600))
        session.endedAt = session.startedAt.addingTimeInterval(52 * 60)
        let state = SessionActions.prepareState(for: session, in: fixture.context)
        #expect(SessionProgress.finishedSeconds(of: session, state: state) == 52 * 60)
    }

    @Test func targetLabelShowsWeightInTheDisplayUnit() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower body", entries: [try fixture.exercise("back-squat")])
        lower.templateEntries[0].targetWeightKilograms = WeightUnit.pounds.kilograms(fromDisplay: 135)
        #expect(lower.templateEntries[0].targetLabel(unit: .pounds) == "3 × 10 @ 135 lb")
    }

    @Test func trendRule() {
        #expect(SBTrend(weight: 87.5, reps: 5, lastWeight: 85, lastReps: 8) == .more)
        #expect(SBTrend(weight: 85, reps: 6, lastWeight: 85, lastReps: 5) == .more)
        #expect(SBTrend(weight: 85, reps: 5, lastWeight: 85, lastReps: 5) == .same)
        #expect(SBTrend(weight: 80, reps: 10, lastWeight: 85, lastReps: 5) == .less)
    }
}
