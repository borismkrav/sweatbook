import Foundation
import SwiftData
import Testing
@testable import Sweatbook

/// Deleting a session from the plan (02 Plan › swipe a row › Delete).
@MainActor
struct PlanRemovalTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// Monday 16 November 2026, noon UTC.
    private var monday: Date { Date(timeIntervalSince1970: 1_794_830_400) }

    private func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: monday)) ?? monday
    }

    /// A saved workout repeating on Mondays and Thursdays, created well before `monday`.
    private func repeating(_ fixture: TrainingFixture) throws -> Workout {
        let workout = Workout(name: "Lower", type: .strength, createdAt: day(-60))
        workout.repeatWeekdays = [2, 5]
        fixture.context.insert(workout)
        try fixture.context.save()
        return workout
    }

    private func names(_ fixture: TrainingFixture, on date: Date) -> [String] {
        Planner.items(
            on: date,
            workouts: (try? fixture.context.fetch(FetchDescriptor<Workout>())) ?? [],
            scheduled: (try? fixture.context.fetch(FetchDescriptor<ScheduledWorkout>())) ?? [],
            sessions: (try? fixture.context.fetch(FetchDescriptor<WorkoutSession>())) ?? [],
            skipped: (try? fixture.context.fetch(FetchDescriptor<SkippedOccurrence>())) ?? [],
            now: monday,
            calendar: calendar
        ).map(\.name)
    }

    @Test func deletingOneRepeatSkipsOnlyThatDay() throws {
        let fixture = try TrainingFixture()
        let lower = try repeating(fixture)

        Planner.removeSession(of: lower, on: day(3), in: fixture.context, calendar: calendar)

        #expect(names(fixture, on: day(3)).isEmpty)
        #expect(names(fixture, on: day(0)) == ["Lower"])
        #expect(names(fixture, on: day(10)) == ["Lower"], "Next Thursday is still planned")
        #expect(lower.repeatWeekdays == [2, 5])
    }

    @Test func deletingAllFutureSessionsKeepsTheOnesBefore() throws {
        let fixture = try TrainingFixture()
        let lower = try repeating(fixture)
        Planner.removeSession(of: lower, on: day(3), in: fixture.context, calendar: calendar)

        Planner.removeSessions(of: lower, from: day(7), now: monday, in: fixture.context, calendar: calendar)

        #expect(lower.repeatWeekdays.isEmpty)
        #expect(names(fixture, on: day(0)) == ["Lower"], "Today stays planned")
        #expect(names(fixture, on: day(3)).isEmpty, "A skipped day stays skipped")
        #expect(names(fixture, on: day(7)).isEmpty)
        #expect(names(fixture, on: day(10)).isEmpty)
        #expect(try fixture.context.fetchCount(FetchDescriptor<SkippedOccurrence>()) == 0)
        #expect(lower.isSaved, "The workout stays in saved workouts")
    }

    @Test func deletingAllFutureSessionsRemovesLaterOneOffDates() throws {
        let fixture = try TrainingFixture()
        let push = Workout(name: "Push", type: .strength)
        fixture.context.insert(push)
        for offset in [1, 4, 8] {
            fixture.context.insert(ScheduledWorkout(workout: push, date: day(offset)))
        }

        Planner.removeSessions(of: push, from: day(4), now: monday, in: fixture.context, calendar: calendar)

        #expect(push.scheduledDates.map(\.date) == [day(1)])
    }

    @Test func deletingASingleExerciseTakesOnlyItsPlanRow() throws {
        let fixture = try TrainingFixture()
        let run = Planner.plan(try fixture.exercise("run"), on: day(2), in: fixture.context, calendar: calendar)
        let done = SessionActions.start(.exercise(run), in: fixture.context, at: day(1))
        SessionActions.finish(done, at: day(1).addingTimeInterval(1_800))

        Planner.unplan(run, in: fixture.context)

        #expect(names(fixture, on: day(2)).isEmpty)
        #expect(try fixture.context.fetchCount(FetchDescriptor<ScheduledWorkout>()) == 0)
        #expect(names(fixture, on: day(1)) == ["Run"], "The session done another day stays in history")
        let removal = PlanRemoval(subject: .exercise(run), day: day(2), calendar: calendar)
        #expect(!removal.hasLaterSessions)
    }

    @Test func onlyRepeatsAndLaterDatesOfferRemovingLaterSessions() throws {
        let fixture = try TrainingFixture()
        let lower = try repeating(fixture)
        let push = Workout(name: "Push", type: .strength)
        fixture.context.insert(push)
        fixture.context.insert(ScheduledWorkout(workout: push, date: day(1)))

        #expect(Planner.hasLaterSessions(of: lower, after: day(3), calendar: calendar))
        #expect(!Planner.hasLaterSessions(of: push, after: day(1), calendar: calendar))
        fixture.context.insert(ScheduledWorkout(workout: push, date: day(5)))
        #expect(Planner.hasLaterSessions(of: push, after: day(1), calendar: calendar))
    }

    @Test func aDoneSessionCantBeRemoved() throws {
        let fixture = try TrainingFixture()
        let lower = try repeating(fixture)
        #expect(!PlanItem(subject: .workout(lower), state: .done, session: nil).canBeRemoved)
        #expect(PlanItem(subject: .workout(lower), state: .skipped, session: nil).canBeRemoved)
    }

    /// Skips refer to their workout by stored identifier, like the live-session state, so a
    /// relationship never makes two schema versions look identical to Core Data.
    @Test func skipsHaveNoRelationships() {
        let schema = Schema(versionedSchema: SweatbookSchemaV9.self)
        let entity = schema.entities.first { $0.name == "SkippedOccurrence" }
        #expect(entity != nil)
        #expect(entity?.relationships.isEmpty == true)
    }

    // MARK: Doing a missed session late

    @Test func aMissedSessionDoneLateLandsOnItsOwnDay() throws {
        let fixture = try TrainingFixture()
        let saturday = day(-2)
        let run = Planner.plan(try fixture.exercise("run"), on: saturday, in: fixture.context, calendar: calendar)

        let session = SessionActions.start(.exercise(run), in: fixture.context, at: monday, plannedFor: saturday, calendar: calendar)
        SessionActions.finish(session, at: monday.addingTimeInterval(2_400), calendar: calendar)

        #expect(session.startedAt == saturday.addingTimeInterval(12 * 3_600))
        #expect(session.endedAt == session.startedAt.addingTimeInterval(2_400))
        #expect(names(fixture, on: saturday) == ["Run"])
        #expect(names(fixture, on: monday).isEmpty)
    }

    @Test func aSessionStartedTodayStaysToday() throws {
        let fixture = try TrainingFixture()
        let lower = try repeating(fixture)

        let session = SessionActions.start(lower, in: fixture.context, at: monday, plannedFor: monday, calendar: calendar)

        #expect(session.startedAt == monday)
    }

    @Test func aSessionRunningPastMidnightKeepsItsRealEnd() throws {
        let fixture = try TrainingFixture()
        let lower = try repeating(fixture)
        let lateEvening = day(1).addingTimeInterval(-1_800)

        let session = SessionActions.start(lower, in: fixture.context, at: lateEvening, calendar: calendar)
        SessionActions.finish(session, at: lateEvening.addingTimeInterval(3_600), calendar: calendar)

        #expect(session.endedAt == lateEvening.addingTimeInterval(3_600))
    }
}
