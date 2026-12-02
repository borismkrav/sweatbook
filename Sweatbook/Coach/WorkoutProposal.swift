import Foundation
import SwiftData

/// A workout Coach proposed through the `propose_workout` tool, validated against the library.
/// Nothing is saved until the person saves or starts it.
struct WorkoutProposal: Hashable {
    struct Item: Hashable {
        let exerciseKey: String
        /// One target per set, in order.
        let sets: [SetTarget]
        /// Set only when the person asked for specific rest; otherwise their default applies.
        let restSeconds: Int?
        let note: String
        /// Shared by neighbouring items done as a superset (two) or circuit (three or more).
        let groupKey: String?

        init(exerciseKey: String, sets: [SetTarget], restSeconds: Int? = nil, note: String = "", groupKey: String? = nil) {
            self.exerciseKey = exerciseKey
            self.sets = sets
            self.restSeconds = restSeconds
            self.note = note
            self.groupKey = groupKey
        }
    }

    let name: String
    let type: WorkoutType
    let why: String?
    let items: [Item]

    enum Failure: Error, Equatable {
        case invalid(String)
    }

    // MARK: Parsing

    /// Reads the tool input. Weights arrive in the person's unit and distances in their distance
    /// unit, so the numbers Coach writes match what they see. Every rejection says what to fix,
    /// since it goes back to Coach as the tool's error.
    static func parse(_ input: JSONValue, unit: WeightUnit, knownKeys: Set<String>) throws(Failure) -> WorkoutProposal {
        guard let name = input["name"]?.stringValue?.trimmingCharacters(in: .whitespaces), !name.isEmpty else {
            throw .invalid("`name` is required.")
        }
        guard let type = input["type"]?.stringValue.flatMap(WorkoutType.init(rawValue:)) else {
            throw .invalid("`type` must be strength, cardio or mobility.")
        }
        guard let rawItems = input["exercises"]?.arrayValue, !rawItems.isEmpty else {
            throw .invalid("`exercises` needs at least one exercise.")
        }
        var items: [Item] = []
        for raw in rawItems {
            guard let key = raw["exercise_key"]?.stringValue, knownKeys.contains(key) else {
                throw .invalid("Unknown exercise_key \(raw["exercise_key"]?.stringValue ?? "(missing)"). Call list_exercises and use a key from it.")
            }
            let group = raw["group"]?.stringValue?.trimmingCharacters(in: .whitespaces)
            items.append(Item(
                exerciseKey: key,
                sets: try sets(of: raw, key: key, unit: unit),
                restSeconds: whole(raw["rest_seconds"]),
                note: raw["note"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                groupKey: group?.isEmpty == false ? group : nil
            ))
        }
        try checkGroups(items)
        return WorkoutProposal(name: name, type: type, why: input["why"]?.stringValue, items: items)
    }

    /// The exercise's sets: `set_plan` one by one, each falling back to the exercise's own
    /// reps, weight, time and distance; else `sets` alike.
    private static func sets(of raw: JSONValue, key: String, unit: WeightUnit) throws(Failure) -> [SetTarget] {
        let base = try target(raw, base: SetTarget(), unit: unit, key: key)
        let sets: [SetTarget]
        if let plan = raw["set_plan"]?.arrayValue {
            sets = try plan.map { (rawSet) throws(Failure) -> SetTarget in
                var set = try target(rawSet, base: base, unit: unit, key: key)
                set.restSeconds = whole(rawSet["rest_seconds"])
                set.note = rawSet["note"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if let kind = rawSet["type"]?.stringValue {
                    guard let parsed = SetTarget.Kind(rawValue: kind.lowercased().replacing("-", with: "_")) else {
                        throw .invalid("Set type \"\(kind)\" for \(key) isn't one of warm_up, working, drop, amrap.")
                    }
                    set.kind = parsed
                }
                return set
            }
        } else if let count = whole(raw["sets"]) {
            sets = Array(repeating: base, count: count)
        } else {
            throw .invalid("\(key) needs `sets` (straight sets) or `set_plan` (sets that differ).")
        }
        guard (1...SetPlan.maxSets).contains(sets.count) else {
            throw .invalid("\(key) has \(sets.count) sets; give it 1 to \(SetPlan.maxSets).")
        }
        for (index, set) in sets.enumerated() {
            if let high = set.repsUpTo, high <= (set.reps ?? 0) {
                throw .invalid("Set \(index + 1) of \(key): reps_max (\(high)) must be above reps (\(set.reps ?? 0)).")
            }
            guard set.kind == .drop else { continue }
            guard index > 0 else {
                throw .invalid("The first set of \(key) is a drop. A drop follows the set it drops from: start with a working set.")
            }
            if let weight = set.weightKilograms, let before = sets[index - 1].weightKilograms, weight >= before {
                throw .invalid("""
                    Set \(index + 1) of \(key) is a drop but isn't lighter than the set before it. Lower its weight, \
                    or for the same weight use a working set with a short rest_seconds (rest-pause, cluster).
                    """)
            }
        }
        return sets
    }

    /// One set's numbers from `raw`, keeping `base`'s for any it leaves out.
    private static func target(_ raw: JSONValue, base: SetTarget, unit: WeightUnit, key: String) throws(Failure) -> SetTarget {
        var set = base
        if let reps = whole(raw["reps"]) { set.reps = reps }
        if let high = whole(raw["reps_max"]) { set.repsUpTo = high }
        if let weight = number(raw["weight"]) { set.weightKilograms = weight > 0 ? unit.kilograms(fromDisplay: weight) : nil }
        if let seconds = whole(raw["seconds"]) { set.seconds = seconds }
        if let distance = number(raw["distance"]) { set.meters = unit.meters(fromDisplay: distance) }
        return set
    }

    /// Exercises of a superset or circuit are done in turn, so they must be listed together.
    private static func checkGroups(_ items: [Item]) throws(Failure) {
        var closed: Set<String> = []
        for (index, item) in items.enumerated() {
            guard let group = item.groupKey else { continue }
            if closed.contains(group) {
                throw .invalid("The exercises in group \"\(group)\" must be listed next to each other, in the order they're done.")
            }
            if index + 1 == items.count || items[index + 1].groupKey != group { closed.insert(group) }
        }
    }

    private static func number(_ value: JSONValue?) -> Double? {
        switch value {
        case .integer(let integer): Double(integer)
        case .number(let number): number
        default: nil
        }
    }

    /// A whole number, also when it arrives as 8.0.
    private static func whole(_ value: JSONValue?) -> Int? {
        guard let number = number(value), number.rounded() == number, abs(number) < Double(Int32.max) else { return nil }
        return Int(number)
    }

    // MARK: Applying

    /// Creates a workout from the proposal. Unsaved workouts are one-offs that can be saved later.
    @discardableResult
    func makeWorkout(in context: ModelContext, isSaved: Bool) -> Workout {
        let workout = Workout(name: name, type: type, isSaved: isSaved)
        context.insert(workout)
        for (entry, position) in entries(in: context).enumerated().map({ ($1, $0) }) {
            entry.position = position
            entry.workout = workout
            context.insert(entry)
        }
        context.saveReportingFailure()
        return workout
    }

    /// New, unattached workout entries for the proposal's exercises.
    func entries(in context: ModelContext) -> [WorkoutExercise] {
        let keys = items.map(\.exerciseKey)
        let exercises = (try? context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { keys.contains($0.key) }))) ?? []
        let byKey = Dictionary(exercises.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        return items.enumerated().compactMap { position, item in
            guard let exercise = byKey[item.exerciseKey] else { return nil }
            let entry = WorkoutExercise(exercise: exercise, position: position)
            entry.setTargets = item.sets
            entry.restSeconds = item.restSeconds
            entry.note = item.note
            entry.groupKey = item.groupKey
            return entry
        }
    }
}

extension ClaudeMessage {
    /// The `propose_workout` calls in this message, in order.
    var workoutProposalInputs: [JSONValue] {
        content.compactMap { block in
            if case .toolUse(_, CoachTools.proposeWorkoutName, let input) = block.kind { input } else { nil }
        }
    }
}
