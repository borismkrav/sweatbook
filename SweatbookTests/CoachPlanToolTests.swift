import Foundation
import SwiftData
import Testing
@testable import Sweatbook

/// Coach's `get_plan` tool: Coach must see planned sessions, not only finished ones.
@MainActor
struct CoachPlanToolTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        calendar.firstWeekday = 2
        return calendar
    }

    /// Wednesday 18 November 2026, noon UTC.
    private var now: Date { Date(timeIntervalSince1970: 1_795_003_200) }

    /// Monday 16 November 2026.
    private var weekStart: Date { calendar.date(byAdding: .day, value: -2, to: calendar.startOfDay(for: now)) ?? now }

    private func plan(_ fixture: TrainingFixture) -> [String: [JSONValue]] {
        let result = CoachTools.plan(from: weekStart, days: 7, unit: .kilograms, in: fixture.context, now: now, calendar: calendar)
        let days = result["days"]?.arrayValue ?? []
        return Dictionary(uniqueKeysWithValues: days.compactMap { day in
            day["date"]?.stringValue.map { ($0, day["workouts"]?.arrayValue ?? []) }
        })
    }

    @Test func showsPlannedDoneAndMissedSessionsDayByDay() throws {
        let fixture = try TrainingFixture()
        let arms = fixture.workout("Arms", entries: [try fixture.exercise("back-squat")])
        arms.createdAt = calendar.date(byAdding: .day, value: -60, to: now) ?? now
        arms.repeatWeekdays = [2, 5] // Mondays and Thursdays
        let run = Planner.plan(try fixture.exercise("run"), on: now, in: fixture.context, calendar: calendar)
        let done = fixture.startSession(arms, at: weekStart.addingTimeInterval(3_600 * 9))
        fixture.log(done, entry: arms.templateEntries[0], weight: 60, reps: 8)
        done.endedAt = done.startedAt.addingTimeInterval(1_800)
        let missed = fixture.workout("Push", entries: [try fixture.exercise("back-squat")])
        fixture.context.insert(ScheduledWorkout(workout: missed, date: calendar.date(byAdding: .day, value: 1, to: weekStart) ?? now))
        try fixture.context.save()

        let days = plan(fixture)

        let monday = try #require(days["2026-11-16"]?.first)
        #expect(monday["workout"]?.stringValue == "Arms")
        #expect(monday["status"]?.stringValue == "done")
        #expect(monday["logged"]?.arrayValue?.first?["sets"]?.arrayValue?.isEmpty == false)

        #expect(days["2026-11-17"]?.first?["status"]?.stringValue == "missed")

        let today = try #require(days["2026-11-18"]?.first)
        #expect(today["workout"]?.stringValue == run.name, "A single planned exercise shows too")
        #expect(today["single_exercise"]?.boolValue == true)
        #expect(today["status"]?.stringValue == "planned for today, not done yet")

        let tomorrow = try #require(days["2026-11-19"]?.first)
        #expect(tomorrow["workout"]?.stringValue == "Arms")
        #expect(tomorrow["status"]?.stringValue == "planned")
        #expect(tomorrow["exercises"]?.arrayValue?.count == 1)
        #expect(tomorrow["single_exercise"] == nil, "A workout of one exercise is still a workout")

        #expect(days["2026-11-20"]?.isEmpty == true)
    }
}
