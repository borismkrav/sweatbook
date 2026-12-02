import Foundation
import SwiftData
import Testing
@testable import Sweatbook

// MARK: - Storage

@MainActor
struct SetTargetStorageTests {
    @Test func setsThatAreAllAlikeStayInTheSingleTargets() throws {
        let fixture = try TrainingFixture()
        let entry = fixture.workout("Legs", entries: [try fixture.exercise("back-squat")]).templateEntries[0]

        entry.setTargets = Array(repeating: SetTarget(reps: 5, weightKilograms: 100), count: 4)

        #expect(entry.setTargetsData == nil)
        #expect(entry.targetSets == 4)
        #expect(entry.targetReps == 5)
        #expect(entry.targetWeightKilograms == 100)
    }

    @Test func setsThatDifferAreStoredOneByOne() throws {
        let fixture = try TrainingFixture()
        let entry = fixture.workout("Legs", entries: [try fixture.exercise("back-squat")]).templateEntries[0]
        let plan = [
            SetTarget(kind: .warmUp, reps: 10, weightKilograms: 40),
            SetTarget(reps: 8, weightKilograms: 100, note: "RPE 9"),
            SetTarget(kind: .drop, reps: 8, weightKilograms: 80),
        ]

        entry.setTargets = plan

        #expect(entry.setTargetsData != nil)
        #expect(entry.setTargets == plan)
        #expect(entry.targetSets == 3)
        #expect(entry.targetWeightKilograms == 100, "The single targets describe the first working set, not the warm-up")
        #expect(entry.setTarget(at: 7) == plan[2], "Sets added past the plan repeat its last set")
    }

    @Test func aRepRangeOrNoteOnEverySetIsStillStoredPerSet() throws {
        let fixture = try TrainingFixture()
        let entry = fixture.workout("Legs", entries: [try fixture.exercise("back-squat")]).templateEntries[0]

        entry.setTargets = Array(repeating: SetTarget(reps: 8, repsUpTo: 12, weightKilograms: 60), count: 3)

        #expect(entry.setTargets.allSatisfy { $0.repsUpTo == 12 })
        #expect(entry.targetLabel(unit: .kilograms) == "3 × 8–12 @ 60 kg")
    }
}

// MARK: - Summaries

struct SetPlanSummaryTests {
    private func sets(_ pairs: [(Int, Double)], kinds: [SetTarget.Kind]? = nil) -> [SetTarget] {
        pairs.enumerated().map { index, pair in
            SetTarget(kind: kinds?[index] ?? .working, reps: pair.0, weightKilograms: pair.1)
        }
    }

    @Test func straightSetsReadAsBefore() {
        let straight = sets([(10, 60), (10, 60), (10, 60)])
        #expect(SetPlan.label(straight, tracking: .weightReps, unit: .kilograms) == "3 × 10 @ 60 kg")
        #expect(SetPlan.scheme(straight, tracking: .weightReps, unit: .kilograms, spaced: false) == "3×10")
        #expect(SetPlan.compact(straight, tracking: .weightReps, unit: .kilograms) == "3×10 · 60")
    }

    @Test func aRampReadsFirstToLast() {
        let pyramid = sets([(12, 60), (10, 65), (8, 70), (6, 75)])
        #expect(SetPlan.label(pyramid, tracking: .weightReps, unit: .kilograms) == "4 × 12–6 @ 60–75 kg")
    }

    @Test func aDropReadsHeavyToLight() {
        let drops = sets([(8, 100), (8, 80), (8, 60)], kinds: [.working, .drop, .drop])
        #expect(SetPlan.label(drops, tracking: .weightReps, unit: .kilograms) == "3 × 8 @ 100–60 kg")
    }

    @Test func aPyramidUpAndDownReadsLowestToHighest() {
        let triangle = sets([(10, 60), (8, 70), (6, 80), (8, 70), (10, 60)])
        #expect(SetPlan.label(triangle, tracking: .weightReps, unit: .kilograms) == "5 × 6–10 @ 60–80 kg")
    }

    @Test func amrapReadsAsMaxOrAFloor() {
        #expect(SetTarget(kind: .amrap).repsText == "MAX")
        #expect(SetTarget(kind: .amrap, reps: 5).repsText == "5+")
        let finisher = Array(repeating: SetTarget(kind: .amrap), count: 3)
        #expect(SetPlan.scheme(finisher, tracking: .repsOnly, unit: .kilograms) == "3 × MAX")
    }

    @Test func tagsNameTheKindAndNote() {
        #expect(SetTarget(reps: 5).tag == nil)
        #expect(SetTarget(kind: .drop).tag == "Drop")
        #expect(SetTarget(kind: .warmUp, note: "Easy").tag == "Warm-up · Easy")
    }

    @Test func dropsAddNoRestToTheEstimate() {
        let drops = sets([(8, 100), (8, 80), (8, 60)], kinds: [.working, .drop, .drop])
        let straight = sets([(8, 100), (8, 100), (8, 100)])
        #expect(SetPlan.estimatedSeconds(drops, tracking: .weightReps, rest: 120) == 3 * 40)
        #expect(SetPlan.estimatedSeconds(straight, tracking: .weightReps, rest: 120) == 3 * 40 + 2 * 120)
    }

    @Test func aSetsOwnRestComesFirst() {
        var cluster = sets([(3, 100), (3, 100), (3, 100)])
        cluster[0].restSeconds = 15
        #expect(SetPlan.plannedRest(after: 0, in: cluster) == 15)
        #expect(SetPlan.plannedRest(after: 1, in: cluster) == nil, "The exercise's rest applies")
    }
}

// MARK: - Groups

struct ExerciseGroupsTests {
    @Test func onlyNeighboursSharingAKeyFormAGroup() {
        let keys: [String?] = ["A", "A", nil, "B", "C", "C", "C", "A"]
        #expect(ExerciseGroups.runs(keys) == [0..<2, 4..<7])
        #expect(ExerciseGroups.label(at: 1, in: keys) == .init(title: "Superset A", position: 2, count: 2))
        #expect(ExerciseGroups.label(at: 5, in: keys) == .init(title: "Circuit B", position: 2, count: 3))
        #expect(ExerciseGroups.label(at: 3, in: keys) == nil, "A lone key is no group")
        #expect(ExerciseGroups.label(at: 7, in: keys) == nil, "The same key away from its group is no group")
    }

    @Test func eachExerciseOfASupersetKnowsItsPartner() {
        let keys: [String?] = [nil, "A", "A"]
        #expect(ExerciseGroups.partner(of: 1, in: keys) == 2)
        #expect(ExerciseGroups.partner(of: 2, in: keys) == 1)
        #expect(ExerciseGroups.partner(of: 0, in: keys) == nil)
        #expect(ExerciseGroups.partner(of: 0, in: ["A", "A", "A"]) == nil, "A circuit has no single partner")
    }

    @Test func aRoundMovesOnThenComesBack() {
        let keys: [String?] = ["A", "A"]
        let next = ExerciseGroups.next(after: 0, keys: keys, complete: [false, false])
        #expect(next?.index == 1 && next?.endsRound == false)
        let back = ExerciseGroups.next(after: 1, keys: keys, complete: [false, false])
        #expect(back?.index == 0 && back?.endsRound == true)
    }

    @Test func aFinishedExerciseDropsOutOfTheRound() {
        let keys: [String?] = ["A", "A"]
        let next = ExerciseGroups.next(after: 0, keys: keys, complete: [false, true])
        #expect(next?.index == 0 && next?.endsRound == true, "Only the first is left: it repeats after a rest")
        #expect(ExerciseGroups.next(after: 0, keys: keys, complete: [true, true]) == nil)
        #expect(ExerciseGroups.next(after: 0, keys: [nil, nil], complete: [false, false]) == nil)
    }

    @Test func aCircuitGoesRoundEveryExercise() {
        let keys: [String?] = ["A", "A", "A"]
        let next = ExerciseGroups.next(after: 1, keys: keys, complete: [false, false, false])
        #expect(next?.index == 2 && next?.endsRound == false)
        let back = ExerciseGroups.next(after: 2, keys: keys, complete: [false, false, false])
        #expect(back?.index == 0 && back?.endsRound == true)
    }

    @Test func normalizingClearsLoneKeysAndSplitsReusedOnes() {
        let keys = ExerciseGroups.normalized(["A", "A", nil, "B", "A", "A"])
        #expect(keys[0] == "A" && keys[1] == "A")
        #expect(keys[2] == nil && keys[3] == nil)
        #expect(keys[4] != nil && keys[4] == keys[5] && keys[4] != "A")
    }
}

// MARK: - Coach proposals

@MainActor
struct SetPlanProposalTests {
    private let keys: Set<String> = ["barbell-bench-press", "pull-up", "barbell-row"]

    private func parse(_ exercises: [JSONValue]) throws -> WorkoutProposal {
        try WorkoutProposal.parse(["name": "Push", "type": "strength", "exercises": .array(exercises)], unit: .pounds, knownKeys: keys)
    }

    @Test func dropSetsKeepEachDropsWeight() throws {
        let proposal = try parse([[
            "exercise_key": "barbell-bench-press", "reps": 8,
            "set_plan": [["weight": 185], ["type": "drop", "weight": 145], ["type": "drop", "weight": 115, "reps": 10.0]],
        ]])
        let sets = try #require(proposal.items.first?.sets)
        #expect(sets.map(\.kind) == [.working, .drop, .drop])
        #expect(sets.map { WeightUnit.pounds.displayWeight(fromKilograms: $0.weightKilograms ?? 0) } == [185, 145, 115])
        #expect(sets.map(\.reps) == [8, 8, 10], "A set takes the exercise's reps unless it gives its own")
    }

    @Test func rejectsADropThatIsNotLighter() {
        #expect(throws: WorkoutProposal.Failure.self) {
            try parse([["exercise_key": "barbell-bench-press", "set_plan": [["weight": 185], ["type": "drop", "weight": 185]]]])
        }
    }

    @Test func rejectsADropAsTheFirstSet() {
        #expect(throws: WorkoutProposal.Failure.self) {
            try parse([["exercise_key": "barbell-bench-press", "set_plan": [["type": "drop", "weight": 100]]]])
        }
    }

    @Test func rejectsUnknownSetTypesAndMissingSets() {
        #expect(throws: WorkoutProposal.Failure.self) {
            try parse([["exercise_key": "barbell-bench-press", "set_plan": [["type": "giant"]]]])
        }
        #expect(throws: WorkoutProposal.Failure.self) {
            try parse([["exercise_key": "barbell-bench-press", "reps": 8]])
        }
        #expect(throws: WorkoutProposal.Failure.self) {
            try parse([["exercise_key": "barbell-bench-press", "sets": 3, "reps": 12, "reps_max": 8]])
        }
    }

    @Test func aRangeAndNotesComeThrough() throws {
        let proposal = try parse([[
            "exercise_key": "barbell-bench-press", "sets": 3, "reps": 8, "reps_max": 12, "note": "3-1-1 tempo",
        ]])
        let item = try #require(proposal.items.first)
        #expect(item.sets.count == 3 && item.sets.allSatisfy { $0.reps == 8 && $0.repsUpTo == 12 })
        #expect(item.note == "3-1-1 tempo")
    }

    @Test func aSupersetMustBeListedTogether() throws {
        let together = try parse([
            ["exercise_key": "pull-up", "sets": 3, "group": "A"],
            ["exercise_key": "barbell-row", "sets": 3, "group": "A"],
        ])
        #expect(together.items.map(\.groupKey) == ["A", "A"])
        #expect(throws: WorkoutProposal.Failure.self) {
            try parse([
                ["exercise_key": "pull-up", "sets": 3, "group": "A"],
                ["exercise_key": "barbell-bench-press", "sets": 3],
                ["exercise_key": "barbell-row", "sets": 3, "group": "A"],
            ])
        }
    }

    @Test func aCircuitCanHaveThreeOrMore() throws {
        let circuit = try parse([
            ["exercise_key": "pull-up", "sets": 3, "group": "A"],
            ["exercise_key": "barbell-row", "sets": 3, "group": "A"],
            ["exercise_key": "barbell-bench-press", "sets": 3, "group": "A"],
        ])
        #expect(circuit.items.map(\.groupKey) == ["A", "A", "A"])
    }

    @Test func aDraftKeepsItsPlanWhenStarted() throws {
        let fixture = try TrainingFixture()
        let plan = [SetTarget(reps: 8, weightKilograms: 100), SetTarget(kind: .drop, reps: 8, weightKilograms: 80)]
        let proposal = WorkoutProposal(name: "Push", type: .strength, why: nil, items: [
            .init(exerciseKey: "barbell-bench-press", sets: plan, note: "Pause", groupKey: "A"),
            .init(exerciseKey: "pull-up", sets: [SetTarget(reps: 8)], groupKey: "A"),
        ])
        let workout = ProposalActions.workoutToStart(proposal, context: fixture.context)

        let entries = workout.templateEntries
        #expect(entries.first?.setTargets == plan)
        #expect(entries.first?.note == "Pause")
        #expect(ExerciseGroups.label(at: 0, in: entries.map(\.groupKey))?.title == "Superset A")
    }

    @Test func coachReadsEachSetOfASavedWorkout() throws {
        let fixture = try TrainingFixture()
        let workout = fixture.workout("Push", entries: [try fixture.exercise("barbell-bench-press")])
        workout.templateEntries[0].setTargets = [SetTarget(reps: 8, weightKilograms: 100), SetTarget(kind: .drop, reps: 8, weightKilograms: 80)]

        let exercise = try #require(CoachTools.exercises(of: workout.templateEntries, unit: .kilograms).arrayValue?.first)

        #expect(exercise["target"]?.stringValue == "2 × 8 @ 100–80 kg")
        #expect(exercise["sets"]?.arrayValue?.compactMap(\.stringValue) == ["100 × 8", "Drop 80 × 8"])
    }
}

// MARK: - Live session

@MainActor
struct SetPlanSessionTests {
    @Test func aDropFollowsWithNoRestOnTheSameExercise() throws {
        let fixture = try TrainingFixture()
        let workout = fixture.workout("Push", entries: [try fixture.exercise("barbell-bench-press"), try fixture.exercise("pull-up")])
        let entries = workout.templateEntries
        entries[0].setTargets = [SetTarget(reps: 8, weightKilograms: 100), SetTarget(kind: .drop, reps: 8, weightKilograms: 80)]
        let session = fixture.startSession(workout)

        let afterTop = SessionProgress.nextStep(afterLoggingSet: 0, at: 0, in: entries, session: session, state: nil, defaultRest: 120)
        #expect(afterTop == .init(rest: 0, position: nil))
        let afterDrop = SessionProgress.nextStep(afterLoggingSet: 1, at: 0, in: entries, session: session, state: nil, defaultRest: 120)
        #expect(afterDrop == .init(rest: 120, position: nil))
    }

    @Test func aSupersetAlternatesAndRestsAfterTheRound() throws {
        let fixture = try TrainingFixture()
        let workout = fixture.workout("Pull", entries: [try fixture.exercise("pull-up"), try fixture.exercise("barbell-row")])
        let entries = workout.templateEntries
        entries.forEach { $0.groupKey = "A" }
        let session = fixture.startSession(workout)

        let toRow = SessionProgress.nextStep(afterLoggingSet: 0, at: 0, in: entries, session: session, state: nil, defaultRest: 90)
        #expect(toRow == .init(rest: 0, position: 1))
        fixture.log(session, entry: entries[0], weight: 0, reps: 8)
        let backToPullUp = SessionProgress.nextStep(afterLoggingSet: 0, at: 1, in: entries, session: session, state: nil, defaultRest: 90)
        #expect(backToPullUp == .init(rest: 90, position: 0))
    }

    @Test func setsThatDifferStartFromTheirOwnTarget() throws {
        let fixture = try TrainingFixture()
        let workout = fixture.workout("Push", entries: [try fixture.exercise("barbell-bench-press")])
        let entry = workout.templateEntries[0]
        entry.setTargets = [SetTarget(reps: 8, weightKilograms: 100), SetTarget(kind: .drop, reps: 10, weightKilograms: 80)]
        let session = fixture.startSession(workout)

        #expect(SessionProgress.startingValue(for: entry, in: session, last: nil).weightKilograms == 100)
        fixture.log(session, entry: entry, weight: 102.5, reps: 8)
        let drop = SessionProgress.startingValue(for: entry, in: session, last: nil)
        #expect(drop.weightKilograms == 80, "The drop starts lighter, not from the set just logged")
        #expect(drop.reps == 10)
    }

    @Test func straightSetsStillCarryTodaysChangesOver() throws {
        let fixture = try TrainingFixture()
        let workout = fixture.workout("Push", entries: [try fixture.exercise("barbell-bench-press")])
        let entry = workout.templateEntries[0]
        let session = fixture.startSession(workout)

        fixture.log(session, entry: entry, weight: 62.5, reps: 9)

        #expect(SessionProgress.startingValue(for: entry, in: session, last: nil) == SetValue(weightKilograms: 62.5, reps: 9))
    }
}

// MARK: - Workout builder

@MainActor
struct WorkoutDraftSetPlanTests {
    @Test func setsNotesAndGroupsSurviveSaving() throws {
        let fixture = try TrainingFixture()
        var draft = WorkoutDraft()
        draft.name = "Pull"
        draft.entries = [
            WorkoutDraft.entry(for: try fixture.exercise("pull-up")),
            WorkoutDraft.entry(for: try fixture.exercise("barbell-row")),
        ]
        draft.entries[0].sets = [SetTarget(kind: .warmUp, reps: 5), SetTarget(kind: .amrap)]
        draft.entries[0].note = "  Full hang  "
        draft.link(0, as: .superset)

        let workout = draft.save(into: nil, context: fixture.context)
        let reopened = WorkoutDraft(workout)

        #expect(reopened.entries[0].sets == draft.entries[0].sets)
        #expect(reopened.entries[0].note == "Full hang")
        #expect(reopened.isLinkedWithNext(0))
    }

    @Test func linkingTwoFreeRowsMakesASupersetAndAThirdMakesACircuit() throws {
        var draft = try Self.draft("pull-up", "barbell-row", "barbell-bench-press")

        #expect(draft.linkChoice(0) == .superset)
        draft.link(0, as: .superset)
        #expect(draft.group(containing: 0) == 0..<2)
        #expect(draft.linkChoice(0) == nil, "Already linked")
        #expect(draft.linkChoice(1) == .extendGroup)
        draft.link(1, as: .circuit)
        #expect(draft.group(containing: 2) == 0..<3, "Three linked is a circuit")
    }

    @Test func linkingTwoSupersetsAsksAndEitherAnswerWorks() throws {
        var paired = try Self.draft("pull-up", "barbell-row", "barbell-bench-press", "back-squat")
        paired.link(0, as: .superset)
        paired.link(2, as: .superset)
        #expect(paired.linkChoice(1) == .ambiguous)

        var circuit = paired
        circuit.link(1, as: .circuit)
        #expect(circuit.group(containing: 0) == 0..<4, "Link all into one circuit")

        paired.link(1, as: .superset)
        #expect(paired.group(containing: 1) == 1..<3, "Just these two pair up")
        #expect(paired.entries[0].groupKey == nil && paired.entries[3].groupKey == nil, "Their old partners stand alone")
    }

    @Test func unlinkingSplitsAGroupWhereTapped() throws {
        var draft = try Self.draft("pull-up", "barbell-row", "barbell-bench-press", "back-squat")
        draft.link(0, as: .superset)
        draft.link(1, as: .circuit)
        draft.link(2, as: .circuit)
        #expect(draft.group(containing: 0) == 0..<4)

        draft.unlinkWithNext(1)
        #expect(draft.group(containing: 0) == 0..<2 && draft.group(containing: 3) == 2..<4, "Split into two supersets")
        draft.unlinkWithNext(0)
        #expect(draft.entries[0].groupKey == nil && draft.entries[1].groupKey == nil)
        draft.unlink(3)
        #expect(draft.entries.allSatisfy { $0.groupKey == nil }, "A group left with one exercise ends")
    }

    @Test func droppingARowIntoACircuitSplitsIt() throws {
        var draft = try Self.draft("pull-up", "barbell-row", "barbell-bench-press", "back-squat", "plank")
        draft.link(0, as: .superset)
        draft.link(1, as: .circuit)
        draft.link(2, as: .circuit)
        let ids = draft.entries.map(\.id)
        draft.move([ids[4]], before: ids[2])
        #expect(draft.group(containing: 0) == 0..<2 && draft.group(containing: 3) == 3..<5)
        #expect(draft.entries[0].groupKey != draft.entries[3].groupKey, "Two separate supersets")
    }

    @Test func swappingASupersetKeepsItAndSplittingItBreaksIt() throws {
        var draft = try Self.draft("pull-up", "barbell-row", "barbell-bench-press")
        draft.link(0, as: .superset)
        let (pullUp, row, bench) = (draft.entries[0].id, draft.entries[1].id, draft.entries[2].id)

        draft.move([row], before: pullUp)
        #expect(draft.entries.map(\.id) == [row, pullUp, bench])
        #expect(draft.isLinkedWithNext(0), "Reversed, the pair is still a superset with the row first")

        draft.move([bench], before: pullUp)
        #expect(draft.entries.map(\.id) == [row, bench, pullUp])
        #expect(draft.entries.allSatisfy { $0.groupKey == nil }, "Pulled apart, the superset ends")
    }

    @Test func movingToTheEndKeepsTheOthersInOrder() throws {
        var draft = try Self.draft("pull-up", "barbell-row", "barbell-bench-press")
        let ids = draft.entries.map(\.id)
        draft.move([ids[0]], before: nil)
        #expect(draft.entries.map(\.id) == [ids[1], ids[2], ids[0]])
    }

    private static func draft(_ keys: String...) throws -> WorkoutDraft {
        let fixture = try TrainingFixture()
        var draft = WorkoutDraft()
        draft.entries = try keys.map { WorkoutDraft.entry(for: try fixture.exercise($0)) }
        return draft
    }
}
