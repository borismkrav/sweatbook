import Foundation
import SwiftData
import Testing
@testable import Sweatbook

@MainActor
struct WorkoutProposalTests {
    @Test func parsesDraftInThePersonsUnits() throws {
        let input: JSONValue = [
            "name": "Upper push", "type": "strength", "why": "Heavy press first.",
            "exercises": [
                ["exercise_key": "barbell-bench-press", "sets": 4, "reps": 6, "weight": 185],
                ["exercise_key": "run", "sets": 1, "distance": 3.1],
            ],
        ]
        let proposal = try WorkoutProposal.parse(input, unit: .pounds, knownKeys: ["barbell-bench-press", "run"])

        #expect(proposal.name == "Upper push")
        #expect(proposal.items.count == 2)
        #expect(proposal.items.first?.sets.count == 4)
        let bench = try #require(proposal.items.first?.sets.first?.weightKilograms)
        #expect(WeightUnit.pounds.displayWeight(fromKilograms: bench) == 185)
        let distance = try #require(proposal.items.last?.sets.first?.meters)
        #expect(WeightUnit.pounds.displayDistance(fromMeters: distance) == 3.1)
    }

    @Test func rejectsUnknownExerciseKeysSoCoachCanCorrectThem() {
        let input: JSONValue = ["name": "Legs", "type": "strength", "exercises": [["exercise_key": "made-up", "sets": 3]]]
        #expect(throws: WorkoutProposal.Failure.self) {
            try WorkoutProposal.parse(input, unit: .pounds, knownKeys: ["back-squat"])
        }
    }

    @Test func startingADraftMakesAnUnsavedWorkout() throws {
        let fixture = try TrainingFixture()
        let proposal = WorkoutProposal(name: "Quick legs", type: .strength, why: nil, items: [
            .init(exerciseKey: "back-squat", sets: Array(repeating: SetTarget(reps: 5, weightKilograms: 100), count: 3), restSeconds: 180),
        ])
        let workout = ProposalActions.workoutToStart(proposal, context: fixture.context)

        #expect(!workout.isSaved)
        #expect(workout.templateEntries.first?.targetWeightKilograms == 100)
        #expect(workout.templateEntries.first?.restSeconds == 180)
    }
}

@MainActor
struct WorkoutDraftTests {
    @Test func removingAndReAddingAnExerciseKeepsItsHistory() throws {
        let fixture = try TrainingFixture()
        let squat = try fixture.exercise("back-squat")
        let lower = fixture.workout("Lower", entries: [squat, try fixture.exercise("leg-press")])
        fixture.finishSession(lower, daysAgo: 3, sets: [(100, 5)])

        var draft = WorkoutDraft(lower)
        draft.entries.removeFirst()
        draft.save(into: lower, context: fixture.context)
        #expect(lower.templateEntries.map(\.name) == ["Leg Press"])

        var readd = WorkoutDraft(lower)
        readd.entries.append(WorkoutDraft.entry(for: squat))
        readd.save(into: lower, context: fixture.context)

        let restored = try #require(lower.templateEntries.last)
        #expect(restored.name == "Back Squat")
        #expect(History.lastPerformance(for: restored)?.sets.first?.weightKilograms == 100)
    }

    @Test func savesRepeatDaysAndOneOffDates() throws {
        let fixture = try TrainingFixture()
        var draft = WorkoutDraft()
        draft.name = " Upper push "
        draft.entries = [WorkoutDraft.entry(for: try fixture.exercise("barbell-bench-press"))]
        draft.repeatWeekdays = [2, 5]
        let tomorrow = Calendar.current.startOfDay(for: .now.addingTimeInterval(86_400))
        draft.dates = [tomorrow]

        let workout = draft.save(into: nil, context: fixture.context)

        #expect(workout.name == "Upper push")
        #expect(workout.isSaved)
        #expect(workout.repeatWeekdays == [2, 5])
        #expect(workout.scheduledDates.map(\.date) == [tomorrow])
    }

    @Test func planningNeedsAChosenDayAndACompleteWorkout() throws {
        let fixture = try TrainingFixture()
        var draft = WorkoutDraft()
        draft.chosenDate = .now
        #expect(!draft.canPlan)

        draft.name = "Upper push"
        draft.entries = [WorkoutDraft.entry(for: try fixture.exercise("barbell-bench-press"))]
        #expect(draft.canPlan)

        draft.chosenDate = nil
        #expect(draft.isComplete)
        #expect(!draft.canPlan)
    }

    @Test func savingPlansTheChosenDayAndKeepsOtherDates() throws {
        let fixture = try TrainingFixture()
        let calendar = Calendar.current
        let tomorrow = calendar.startOfDay(for: .now.addingTimeInterval(86_400))
        let nextWeek = try #require(calendar.date(byAdding: .day, value: 7, to: tomorrow))
        var draft = WorkoutDraft()
        draft.name = "Upper push"
        draft.entries = [WorkoutDraft.entry(for: try fixture.exercise("barbell-bench-press"))]
        draft.dates = [tomorrow]
        draft.chosenDate = nextWeek.addingTimeInterval(3_600)

        let workout = draft.save(into: nil, context: fixture.context)

        #expect(Set(workout.scheduledDates.map(\.date)) == [tomorrow, nextWeek])
    }
}

@MainActor
struct SessionProgressTests {
    @Test func exerciseAddedMidSessionJoinsTheSessionAndTheWorkout() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [try fixture.exercise("back-squat")])
        let today = fixture.startSession(lower)
        SessionActions.add(try fixture.exercise("plank"), to: lower, in: fixture.context)
        let next = fixture.startSession(lower)

        #expect(SessionProgress.entries(for: today).map(\.name) == ["Back Squat", "Plank"])
        #expect(lower.templateEntries.map(\.name) == ["Back Squat", "Plank"])
        #expect(SessionProgress.entries(for: next).map(\.name) == ["Back Squat", "Plank"])
    }

    @Test func nextIncompleteSkipsFinishedExercises() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [
            try fixture.exercise("back-squat"), try fixture.exercise("leg-press"), try fixture.exercise("leg-extension"),
        ])
        let session = fixture.startSession(lower)
        let entries = SessionProgress.entries(for: session)
        for _ in 0..<3 { fixture.log(session, entry: entries[1], weight: 100, reps: 10) }

        #expect(SessionProgress.nextIncomplete(after: 0, in: entries, session: session) == 2)
        for _ in 0..<3 {
            fixture.log(session, entry: entries[0], weight: 100, reps: 5)
            fixture.log(session, entry: entries[2], weight: 40, reps: 12)
        }
        #expect(SessionProgress.nextIncomplete(after: 0, in: entries, session: session) == nil)
    }

    @Test func nextExerciseFinishesOnTheLastExerciseEvenWithOneSkipped() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [
            try fixture.exercise("back-squat"), try fixture.exercise("leg-press"), try fixture.exercise("leg-extension"),
        ])
        let session = fixture.startSession(lower)
        let entries = SessionProgress.entries(for: session)
        for _ in 0..<3 { fixture.log(session, entry: entries[1], weight: 100, reps: 10) }

        #expect(SessionProgress.advance(from: 1, in: entries, session: session) == 2)
        #expect(SessionProgress.advance(from: 2, in: entries, session: session) == nil, "Last exercise: Finish workout")
        for _ in 0..<3 { fixture.log(session, entry: entries[2], weight: 40, reps: 12) }
        #expect(SessionProgress.advance(from: 1, in: entries, session: session) == 0, "Skipped earlier exercise comes next")
        for _ in 0..<3 { fixture.log(session, entry: entries[0], weight: 100, reps: 5) }
        #expect(SessionProgress.advance(from: 1, in: entries, session: session) == nil, "Nothing left: Finish workout")
    }

    @Test func aSupersetShowsTogetherAndUpNextSkipsIt() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [
            try fixture.exercise("back-squat"), try fixture.exercise("leg-press"), try fixture.exercise("leg-extension"),
        ])
        let session = fixture.startSession(lower)
        let entries = SessionProgress.entries(for: session)
        entries[0].groupKey = "A"
        entries[1].groupKey = "A"

        #expect(SessionProgress.shownPositions(at: 1, in: entries) == 0..<2)
        #expect(SessionProgress.shownPositions(at: 2, in: entries) == 2..<3)
        #expect(SessionProgress.nextIncomplete(after: 1, in: entries, session: session, excluding: 0..<2) == 2)
        for _ in 0..<3 { fixture.log(session, entry: entries[0], weight: 100, reps: 5) }
        #expect(SessionProgress.advance(from: 0, in: entries, session: session) == 1, "Its partner still has sets")
        for _ in 0..<3 { fixture.log(session, entry: entries[1], weight: 100, reps: 10) }
        #expect(SessionProgress.advance(from: 1, in: entries, session: session) == 2, "Then on past the pair")
    }

    @Test func aCircuitShowsOneAtATimeAndCountsRounds() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [
            try fixture.exercise("back-squat"), try fixture.exercise("leg-press"),
            try fixture.exercise("leg-extension"), try fixture.exercise("plank"),
        ])
        let session = fixture.startSession(lower)
        let entries = SessionProgress.entries(for: session)
        entries.prefix(3).forEach { $0.groupKey = "A" }

        #expect(SessionProgress.shownPositions(at: 1, in: entries) == 1..<2, "A circuit shows the current exercise")
        #expect(SessionProgress.group(at: 1, in: entries) == 0..<3)
        #expect(SessionProgress.round(of: 0..<3, in: entries, session: session).current == 1)
        fixture.log(session, entry: entries[0], weight: 100, reps: 5)
        fixture.log(session, entry: entries[1], weight: 100, reps: 10)
        #expect(SessionProgress.round(of: 0..<3, in: entries, session: session).current == 1, "Leg extension is still on round 1")
        fixture.log(session, entry: entries[2], weight: 40, reps: 12)
        #expect(SessionProgress.round(of: 0..<3, in: entries, session: session).current == 2)
        #expect(SessionProgress.advance(from: 2, in: entries, session: session) == 0, "Round again")
    }

    @Test func nextSetStartsFromThisSessionThenLastTimeThenTarget() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [try fixture.exercise("back-squat")])
        let entry = lower.templateEntries[0]
        entry.targetWeightKilograms = 60
        let fresh = fixture.startSession(lower)
        #expect(SessionProgress.startingValue(for: entry, in: fresh, last: nil).weightKilograms == 60)

        fixture.finishSession(lower, daysAgo: 7, sets: [(80, 8)])
        let last = History.lastPerformance(for: entry, excluding: fresh)
        #expect(SessionProgress.startingValue(for: entry, in: fresh, last: last).weightKilograms == 80)

        fixture.log(fresh, entry: entry, weight: 85, reps: 5)
        #expect(SessionProgress.startingValue(for: entry, in: fresh, last: last).weightKilograms == 85)
    }

    @Test func discardingAnUnsavedOneOffRemovesTheWorkoutToo() throws {
        let fixture = try TrainingFixture()
        let oneOff = Workout(name: "Hotel gym", type: .strength, isSaved: false)
        fixture.context.insert(oneOff)
        let session = fixture.startSession(oneOff)

        SessionActions.discard(session, in: fixture.context)

        #expect(try fixture.context.fetchCount(FetchDescriptor<Workout>()) == 0)
        #expect(SessionActions.activeSession(in: fixture.context) == nil)
    }
}

@MainActor
struct EquipmentFilterTests {
    @Test func noEquipmentMeansEverythingIsAvailable() throws {
        let fixture = try TrainingFixture()
        #expect(EquipmentFilter(equipment: []).isAvailable(try fixture.exercise("leg-press")))
    }

    @Test func kindsNeedAMatchingItemThatIsOn() throws {
        let fixture = try TrainingFixture()
        let dumbbells = Equipment(name: "Dumbbells", category: .freeWeights)
        let filter = EquipmentFilter(equipment: [dumbbells])

        #expect(filter.isAvailable(try fixture.exercise("dumbbell-curl")))
        #expect(!filter.isAvailable(try fixture.exercise("leg-press")))
        #expect(filter.isAvailable(try fixture.exercise("push-up")))

        dumbbells.isAvailable = false
        #expect(!filter.isAvailable(try fixture.exercise("dumbbell-curl")))
    }
}

@MainActor
struct EquipmentCatalogTests {
    @Test func keysAndNamesAreUnique() {
        let items = EquipmentCatalog.items
        #expect(Set(items.map(\.key)).count == items.count)
        #expect(Set(items.map { $0.name.lowercased() }).count == items.count)
    }

    @Test func everythingIsListedInCategoryOrder() {
        let sections = EquipmentCatalog.sections(matching: "")
        #expect(sections.flatMap(\.items).count == EquipmentCatalog.items.count)
        let order = EquipmentCategory.allCases
        let indices = sections.compactMap { order.firstIndex(of: $0.category) }
        #expect(indices == indices.sorted())
    }

    @Test func searchMatchesPartOfANameIgnoringCase() {
        let names = EquipmentCatalog.sections(matching: "  KETTLE ").flatMap(\.items).map(\.name)
        #expect(names == ["Kettlebell"])
        #expect(EquipmentCatalog.sections(matching: "zzz").isEmpty)
    }

    @Test func namesMatchIgnoringCaseAccentsAndSpaces() {
        let names = EquipmentNames(["  dumbbells", "Résistance bands"])
        #expect(names.contains("Dumbbells"))
        #expect(names.contains("Resistance Bands"))
        #expect(!names.contains("Kettlebell"))
    }

    @Test func addingSkipsWhatTheGymAlreadyHas() throws {
        let fixture = try TrainingFixture()
        let existing = Equipment(name: "dumbbells", category: .freeWeights)
        fixture.context.insert(existing)

        let added = EquipmentCatalog.add(["dumbbells", "kettlebell", "jump-rope"], to: fixture.context, existing: [existing])

        let items = try fixture.context.fetch(FetchDescriptor<Equipment>())
        #expect(added == 2)
        #expect(Set(items.map(\.name)) == ["dumbbells", "Kettlebell", "Jump rope"])
        let rope = try #require(items.first { $0.name == "Jump rope" })
        #expect(rope.category == .accessories)
        #expect(rope.isAvailable)
    }

    @Test func accessoriesCountForBandExercises() throws {
        let fixture = try TrainingFixture()
        let bands = Equipment(name: "Resistance bands", category: .accessories)
        #expect(EquipmentFilter(equipment: [bands]).isAvailable(try fixture.exercise("band-pull-apart")))
    }
}

@MainActor
struct MuscleGroupFilterTests {
    @Test func noGroupsMeansEveryExercise() throws {
        let fixture = try TrainingFixture()
        let filter = MuscleGroupFilter()
        #expect(filter.isAll)
        #expect(filter.includes(try fixture.exercise("leg-press")))
    }

    @Test func severalGroupsIncludeExercisesFromAnyOfThem() throws {
        let fixture = try TrainingFixture()
        let squat = try fixture.exercise("back-squat")
        let curl = try fixture.exercise("dumbbell-curl")
        let pushUp = try fixture.exercise("push-up")
        var filter = MuscleGroupFilter()
        filter.toggle(try #require(squat.muscleGroup?.key))
        filter.toggle(try #require(curl.muscleGroup?.key))

        #expect(filter.includes(squat))
        #expect(filter.includes(curl))
        #expect(!filter.includes(pushUp))

        filter.toggle(try #require(curl.muscleGroup?.key))
        #expect(!filter.includes(curl))
    }

    @Test func summaryNamesOneGroupAndCountsSeveral() throws {
        let fixture = try TrainingFixture()
        let groups = try fixture.context.fetch(FetchDescriptor<MuscleGroup>())
        var filter = MuscleGroupFilter()
        #expect(filter.summary(in: groups) == "All")

        filter.toggle("chest")
        #expect(filter.summary(in: groups) == "Chest")

        filter.toggle("quads")
        filter.toggle("calves")
        #expect(filter.summary(in: groups) == "3 groups")

        filter.clear()
        #expect(filter.isAll)
    }
}

@MainActor
struct HistoryExportTests {
    @Test func exportsOneRowPerSetInTheDisplayUnit() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower, heavy", entries: [try fixture.exercise("back-squat")])
        fixture.finishSession(lower, daysAgo: 1, sets: [(WeightUnit.pounds.kilograms(fromDisplay: 225), 5)])

        let csv = HistoryExport.csv(sessions: lower.sessions, unit: .pounds)
        let lines = csv.split(separator: "\n")

        #expect(lines.count == 2)
        #expect(lines[0].hasPrefix("Date,Workout,Exercise,Set,Weight (lb)"))
        #expect(lines[1].contains("\"Lower, heavy\",Back Squat,1,225,5"))
    }
}

@MainActor
struct WorkoutDraftEqualityTests {
    @Test func copiesOfOneDraftCompareEqualUntilEdited() throws {
        let fixture = try TrainingFixture()
        let lower = fixture.workout("Lower", entries: [try fixture.exercise("back-squat")])
        let base = WorkoutDraft(lower)
        var edited = base
        #expect(edited == base)
        edited.entries[0].sets.append(edited.entries[0].sets[0])
        #expect(edited != base)
    }
}

struct CoachSnapshotAdaptationTests {
    @Test func conversationsFollowTheCurrentProviderAndModel() {
        let saved = ClaudeAgent.Snapshot(transcript: [], pendingToolResults: [], model: "anthropic.claude-sonnet-5-5")
        var settings = CoachSettings()
        settings.provider = .anthropic
        #expect(CoachConversationModel.adapted(saved, to: settings).model == "claude-sonnet-5-5")

        settings.model = .opus
        #expect(CoachConversationModel.adapted(saved, to: settings).model == "claude-opus-5-5")
    }

    @Test func aConversationOnTheFallbackStaysOnIt() {
        let saved = ClaudeAgent.Snapshot(transcript: [], pendingToolResults: [], model: "anthropic.claude-sonnet-5")
        var settings = CoachSettings()
        settings.provider = .anthropic
        #expect(CoachConversationModel.adapted(saved, to: settings).model == "claude-sonnet-5")

        settings.provider = .bedrock
        #expect(CoachConversationModel.adapted(saved, to: settings).model == "global.anthropic.claude-sonnet-5")
    }
}

@MainActor
struct CoachTurnTests {
    private func toolUse(_ name: String, input: JSONValue = [:]) -> ContentBlock {
        ContentBlock(json: ["type": "tool_use", "id": .string("call-\(name)"), "name": .string(name), "input": input])
    }

    @Test func toolCallsAndResultsDoNotCountAsMessages() {
        let transcript: [ClaudeMessage] = [
            .user("Plan me a leg day"),
            ClaudeMessage(role: .assistant, content: [ContentBlock(json: ["type": "thinking", "thinking": ""]), toolUse("read_profile")]),
            ClaudeMessage(role: .user, content: [.toolResult(toolUseID: "call-read_profile", content: "{}")]),
            ClaudeMessage(role: .assistant, content: [.text("Here's a leg day.")]),
        ]
        let turns = CoachTurn.turns(in: transcript, unit: .pounds, knownKeys: [])

        #expect(turns.count == 2)
        guard case .coach(let text, _)? = turns.last else { Issue.record("Expected a Coach turn"); return }
        #expect(text == "Here's a leg day.")
    }

    @Test func aDraftWithoutTextIsItsOwnCoachTurn() {
        let draft: JSONValue = ["name": "Legs", "type": "strength", "exercises": [["exercise_key": "back-squat", "sets": 3]]]
        let transcript: [ClaudeMessage] = [
            .user("Make it shorter"),
            ClaudeMessage(role: .assistant, content: [toolUse(CoachTools.proposeWorkoutName, input: draft)]),
        ]
        let turns = CoachTurn.turns(in: transcript, unit: .pounds, knownKeys: ["back-squat"])

        #expect(turns.count == 2)
        guard case .coach(_, let proposals)? = turns.last else { Issue.record("Expected a Coach turn"); return }
        #expect(proposals.count == 1)
    }

    @Test func theReplyBeingWrittenIsHeldOutOfTheSettledTurns() {
        let turns: [CoachTurn] = [.person("Plan me a leg day"), .coach("Here's a leg day.", [])]
        let split = CoachTurn.splittingLiveReply(turns, pendingMessage: "Plan me a leg day")

        #expect(split.settled.count == 1)
        #expect(split.liveText == "Here's a leg day.")
    }

    @Test func aFinishedReplyStaysSettled() {
        let turns: [CoachTurn] = [.person("Plan me a leg day"), .coach("Here's a leg day.", [])]
        let split = CoachTurn.splittingLiveReply(turns, pendingMessage: nil)

        #expect(split.settled.count == 2)
        #expect(split.liveText.isEmpty)
    }

    @Test func thePreviousReplyStaysSettledBeforeTheNewMessageIsSent() {
        let turns: [CoachTurn] = [.person("Plan me a leg day"), .coach("Here's a leg day.", [])]
        let split = CoachTurn.splittingLiveReply(turns, pendingMessage: "Make it shorter")

        #expect(split.settled.count == 2)
        #expect(split.liveText.isEmpty)
    }
}

@MainActor
struct CalendarMonthTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: year, month: month, day: day)))
    }

    @Test func laysOutTheMonthFromTheFirstWeekday() throws {
        // 1 November 2026 is a Sunday, the last column when weeks start on Monday.
        let month = CalendarMonth(containing: try date(2026, 11, 18), calendar: calendar)
        let cells = month.cells

        #expect(cells.count == CalendarMonth.cellCount)
        #expect(cells.prefix(6).allSatisfy { $0.day == nil })
        #expect(cells[6].day == (try date(2026, 11, 1)))
        #expect(cells.compactMap(\.day).count == 30)
        #expect(cells.compactMap(\.day).last == (try date(2026, 11, 30)))
        #expect(month.weekdaySymbols.first == calendar.veryShortStandaloneWeekdaySymbols[1])
    }

    @Test func stepsAcrossYears() throws {
        let december = CalendarMonth(containing: try date(2026, 12, 31), calendar: calendar)

        #expect(december.adding(months: 1).start == (try date(2027, 1, 1)))
        #expect(december.adding(months: -12).start == (try date(2025, 12, 1)))
    }

    @Test func titleShowsTheYearOnlyOutsideTheCurrentOne() throws {
        let now = try date(2026, 11, 18)
        let month = CalendarMonth(containing: now, calendar: calendar)

        #expect(!month.title(now: now).contains("2026"))
        #expect(month.adding(months: 2).title(now: now).contains("2027"))
    }
}
