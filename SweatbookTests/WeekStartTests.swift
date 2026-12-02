import Foundation
import Testing
@testable import Sweatbook

/// Any weekday can start the week, and Plan and volume per week follow it.
@MainActor
struct WeekStartTests {
    /// Saturday 14 November 2026, noon UTC.
    private let now = Date(timeIntervalSince1970: 1_794_657_600)

    private func calendar(firstWeekday: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    private func day(_ offset: Int) throws -> Date {
        try #require(calendar(firstWeekday: 2).date(byAdding: .day, value: offset, to: now))
    }

    @Test func settingsOffersEveryDayInTheDevicesWeekOrder() {
        let sundayFirst = calendar(firstWeekday: 1)
        let mondayFirst = calendar(firstWeekday: 2)

        #expect(WeekStartOptions.radioOptions(calendar: sundayFirst).map(\.value) == [1, 2, 3, 4, 5, 6, 7])
        #expect(WeekStartOptions.radioOptions(calendar: mondayFirst).map(\.value) == [2, 3, 4, 5, 6, 7, 1])
        #expect(WeekStartOptions.radioOptions(calendar: mondayFirst).first?.title == mondayFirst.standaloneWeekdaySymbols[1])
    }

    @Test func profileCalendarStartsOnTheChosenDay() {
        let profile = UserProfile()
        #expect(UserProfile.calendar(for: nil).firstWeekday == 2, "Monday before a profile exists")

        profile.firstWeekday = 4
        #expect(UserProfile.calendar(for: profile).firstWeekday == 4)
        #expect(Weekdays.ordered(calendar: UserProfile.calendar(for: profile)).first == 4, "Repeat days and month grids lead with it")
    }

    @Test func volumePerWeekSplitsOnTheChosenDay() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [try fixture.exercise("back-squat")])
        for (offset, kilograms) in [(-4, 100.0), (-3, 50.0)] {  // Tuesday 10 and Wednesday 11 November
            let session = fixture.startSession(lower, at: try day(offset))
            fixture.log(session, entry: lower.templateEntries[0], weight: kilograms, reps: 1)
            session.endedAt = session.startedAt.addingTimeInterval(3_600)
        }
        let sessions = lower.sessions

        let monday = Stats.weeklyVolume(sessions: sessions, weeks: 2, now: now, calendar: calendar(firstWeekday: 2))
        let wednesday = Stats.weeklyVolume(sessions: sessions, weeks: 2, now: now, calendar: calendar(firstWeekday: 4))

        #expect(monday.map(\.kilograms) == [0, 150])
        #expect(wednesday.map(\.kilograms) == [100, 50])
        #expect(wednesday.last?.start == calendar(firstWeekday: 4).startOfDay(for: try day(-3)), "The bar is labeled with the Wednesday")
    }

    @Test func planWeeksStartOnTheChosenDay() throws {
        let friday = try day(-1)

        #expect(Planner.weekOffset(of: friday, from: now, calendar: calendar(firstWeekday: 2)) == 0)
        #expect(Planner.weekOffset(of: friday, from: now, calendar: calendar(firstWeekday: 7)) == -1,
                "With Saturday first, today starts a new week")
    }
}
