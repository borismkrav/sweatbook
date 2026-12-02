import Foundation

// MARK: - Set target

/// What one set of an exercise asks for. A workout keeps one per set, so the sets of an exercise
/// can differ: warm-ups, ramps and pyramids, a top set with back-offs, drop sets, AMRAP finishers,
/// cluster and rest-pause sets, intervals.
nonisolated struct SetTarget: Codable, Hashable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        case warmUp = "warm_up"
        case working
        /// Done straight after the set before it, with no rest, usually lighter.
        case drop
        /// As many reps as possible; `reps`, when set, is the floor to beat.
        case amrap

        var label: String {
            switch self {
            case .warmUp: String(localized: "Warm-up")
            case .working: String(localized: "Working")
            case .drop: String(localized: "Drop")
            case .amrap: String(localized: "AMRAP")
            }
        }
    }

    var kind: Kind = .working
    var reps: Int?
    /// The top of a rep range ("8–12"), nil for an exact count.
    var repsUpTo: Int?
    var weightKilograms: Double?
    var seconds: Int?
    var meters: Double?
    /// Rest after this set, when it differs from the exercise's (cluster and rest-pause sets).
    var restSeconds: Int?
    /// Effort or cues for this set alone ("RPE 9", "Top set", "Pause at the bottom").
    var note: String = ""

    /// The numbers to start logging from.
    var value: SetValue { SetValue(weightKilograms: weightKilograms, reps: reps, seconds: seconds, meters: meters) }

    /// A set the exercise's single targets can describe: no kind, range, rest or note of its own.
    var isPlain: Bool { kind == .working && repsUpTo == nil && restSeconds == nil && note.isEmpty }

    /// "8", "8–12", "5+" (AMRAP with a floor), "MAX" (AMRAP without one).
    var repsText: String {
        if kind == .amrap { return reps.map { "\($0)+" } ?? String(localized: "MAX") }
        let low = reps ?? 0
        guard let high = repsUpTo, high > low else { return "\(low)" }
        return "\(low)–\(high)"
    }

    /// The set as a set list shows it: "60 × 8–12", "× MAX", "00:45", "400 m".
    func valueText(tracking: TrackingType, unit: WeightUnit) -> String {
        switch tracking {
        case .weightReps:
            guard let weightKilograms, weightKilograms > 0 else { return "× \(repsText)" }
            return "\(Format.weightNumber(kilograms: weightKilograms, unit: unit)) × \(repsText)"
        case .repsOnly: return "× \(repsText)"
        case .time: return Format.clock(seconds: seconds ?? 0)
        case .distance: return Format.distance(meters: meters ?? 0, unit: unit)
        }
    }

    /// "Drop", "Warm-up · Easy pace", "RPE 9"; nil for a plain working set.
    var tag: String? {
        let parts = [kind == .working ? nil : kind.label, note.isEmpty ? nil : note].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

// MARK: - Sets of an exercise

/// Reading a whole exercise's sets: how they're summed up in a row, how long they take, and the
/// rest each set is followed by.
nonisolated enum SetPlan {
    /// The most sets one exercise can have: enough for a 30-minute EMOM or a long run of drops.
    static let maxSets = 50

    /// True when one set's targets, repeated, describe every set.
    static func isUniform(_ sets: [SetTarget]) -> Bool {
        guard let first = sets.first else { return true }
        return first.isPlain && sets.allSatisfy { $0 == first }
    }

    /// Rest after set `index` that the plan itself sets: the set's own rest, or none before a
    /// drop. Nil means the exercise's rest applies.
    static func plannedRest(after index: Int, in sets: [SetTarget]) -> Int? {
        guard sets.indices.contains(index) else { return nil }
        if let rest = sets[index].restSeconds { return rest }
        if sets.indices.contains(index + 1), sets[index + 1].kind == .drop { return 0 }
        return nil
    }

    /// Rough time for the sets: work plus the rest between them.
    static func estimatedSeconds(_ sets: [SetTarget], tracking: TrackingType, rest: Int) -> Int {
        let work = sets.reduce(0) { total, set in
            let seconds = switch tracking {
            case .weightReps, .repsOnly: 40
            case .time: set.seconds ?? 60
            // An easy pace of six minutes per kilometer.
            case .distance: Int((set.meters ?? 0) / 1000 * 360)
            }
            return total + seconds
        }
        let rests = sets.indices.dropLast().reduce(0) { $0 + (plannedRest(after: $1, in: sets) ?? rest) }
        return work + rests
    }

    // MARK: Summaries

    /// "3 × 10 @ 135 lb", "4 × 12–6 @ 60–80 kg" (a pyramid), "3 × 00:45", "3.1 mi", "8 × 400 m".
    static func label(_ sets: [SetTarget], tracking: TrackingType, unit: WeightUnit) -> String {
        let count = sets.count
        switch tracking {
        case .weightReps:
            let base = "\(count) × \(reps(sets))"
            guard let load = load(sets, unit: unit) else { return base }
            return "\(base) @ \(load) \(unit.symbol)"
        case .repsOnly:
            return "\(count) × \(reps(sets))"
        case .time:
            return "\(count) × \(time(sets))"
        case .distance:
            let distance = distance(sets, unit: unit)
            return count > 1 ? "\(count) × \(distance)" : distance
        }
    }

    /// Sets × reps without the load: "3 × 10", or "4×6" when `spaced` is false for dense rows.
    static func scheme(_ sets: [SetTarget], tracking: TrackingType, unit: WeightUnit, spaced: Bool = true) -> String {
        let times = spaced ? " × " : "×"
        return switch tracking {
        case .weightReps, .repsOnly: "\(sets.count)\(times)\(reps(sets))"
        case .time: "\(sets.count)\(times)\(time(sets))"
        case .distance: distance(sets, unit: unit)
        }
    }

    /// The scheme with the load, for the workout builder's rows: "4×6 · 135", "4×12–6 · 60–80".
    static func compact(_ sets: [SetTarget], tracking: TrackingType, unit: WeightUnit) -> String {
        let scheme = scheme(sets, tracking: tracking, unit: unit, spaced: false)
        guard tracking == .weightReps, let load = load(sets, unit: unit) else { return scheme }
        return "\(scheme) · \(load)"
    }

    /// One rep target for every set, else the span of their counts.
    static func reps(_ sets: [SetTarget]) -> String {
        let texts = sets.map(\.repsText)
        if let first = texts.first, texts.allSatisfy({ $0 == first }) { return first }
        let counts = sets.compactMap { $0.kind == .amrap && $0.reps == nil ? nil : ($0.reps ?? 0) }
        return span(counts) { "\($0)" } ?? String(localized: "MAX")
    }

    /// The weights in the display unit, without the symbol: "135", "100–60"; nil with no weights.
    static func load(_ sets: [SetTarget], unit: WeightUnit) -> String? {
        let weights = sets.compactMap(\.weightKilograms).filter { $0 > 0 }
        return span(weights) { Format.weightNumber(kilograms: $0, unit: unit) }
    }

    /// The times: "00:45", "00:20–00:40".
    static func time(_ sets: [SetTarget]) -> String {
        span(sets.map { $0.seconds ?? 0 }) { Format.clock(seconds: $0) } ?? Format.clock(seconds: 0)
    }

    /// The distances with the unit: "5 km", "400–800 m".
    static func distance(_ sets: [SetTarget], unit: WeightUnit) -> String {
        let meters = sets.map { $0.meters ?? 0 }
        guard let first = meters.first, meters.contains(where: { $0 != first }) else {
            return Format.distance(meters: meters.first ?? 0, unit: unit)
        }
        let numbers = span(meters) { unit.displayDistance(fromMeters: $0).formatted(.number.precision(.fractionLength(0...2))) }
        return "\(numbers ?? "") \(unit.distanceSymbol)"
    }

    /// One value when all are equal; first to last when they only rise or only fall (a ramp, a
    /// drop); lowest to highest otherwise (a pyramid up and back down). Nil for no values.
    static func span<Value: Comparable>(_ values: [Value], format: (Value) -> String) -> String? {
        guard let first = values.first, let last = values.last, let low = values.min(), let high = values.max() else { return nil }
        if low == high { return format(first) }
        let pairs = zip(values, values.dropFirst())
        let isMonotonic = pairs.allSatisfy { $0 <= $1 } || pairs.allSatisfy { $0 >= $1 }
        return isMonotonic ? "\(format(first))–\(format(last))" : "\(format(low))–\(format(high))"
    }
}

// MARK: - Workout exercise

extension WorkoutExercise {
    /// Every set's target, in order. Sets that are all the same live in the `target…` values;
    /// sets that differ are stored one by one. Writing keeps the `target…` values describing a
    /// working set either way, so nothing that reads them alone is ever wrong about the count.
    var setTargets: [SetTarget] {
        get {
            if let setTargetsData, let sets = try? JSONDecoder().decode([SetTarget].self, from: setTargetsData), !sets.isEmpty {
                return sets
            }
            let set = SetTarget(reps: targetReps, weightKilograms: targetWeightKilograms, seconds: targetSeconds, meters: targetMeters)
            return Array(repeating: set, count: max(1, targetSets))
        }
        set {
            guard let first = newValue.first(where: { $0.kind != .warmUp }) ?? newValue.first else { return }
            targetSets = newValue.count
            targetReps = first.reps
            targetWeightKilograms = first.weightKilograms
            targetSeconds = first.seconds
            targetMeters = first.meters
            setTargetsData = SetPlan.isUniform(newValue) ? nil : try? JSONEncoder().encode(newValue)
        }
    }

    /// The target for set `index`; sets added past the plan repeat its last set.
    func setTarget(at index: Int) -> SetTarget {
        let sets = setTargets
        return sets.indices.contains(index) ? sets[index] : sets[sets.count - 1]
    }
}

// MARK: - Supersets and circuits

/// Neighbouring exercises that share a group key are done together, a set of each in turn: a
/// superset (two) or a circuit (three or more). Keys are compared only between neighbours, so a
/// lone key or one split by another exercise forms no group.
nonisolated enum ExerciseGroups {
    struct Label: Equatable {
        /// "Superset A", "Circuit B"
        let title: String
        /// 1-based place of the exercise in its group.
        let position: Int
        let count: Int
    }

    /// The groups, as ranges of positions with two or more exercises each.
    static func runs(_ keys: [String?]) -> [Range<Int>] {
        var runs: [Range<Int>] = []
        var start = 0
        while start < keys.count {
            var end = start + 1
            if let key = keys[start] {
                while end < keys.count, keys[end] == key { end += 1 }
            }
            if end - start > 1 { runs.append(start..<end) }
            start = end
        }
        return runs
    }

    /// A group of three or more is a circuit; two is a superset.
    static func isCircuit(_ run: Range<Int>) -> Bool { run.count > 2 }

    static func run(containing index: Int, in keys: [String?]) -> Range<Int>? {
        runs(keys).first { $0.contains(index) }
    }

    /// How the exercise at `index` is labelled, or nil when it stands alone.
    static func label(at index: Int, in keys: [String?]) -> Label? {
        let all = runs(keys)
        guard let order = all.firstIndex(where: { $0.contains(index) }) else { return nil }
        let run = all[order]
        let letter = order < 26 ? String(UnicodeScalar(UInt8(65 + order))) : "\(order + 1)"
        let title = isCircuit(run) ? String(localized: "Circuit \(letter)") : String(localized: "Superset \(letter)")
        return Label(title: title, position: index - run.lowerBound + 1, count: run.count)
    }

    /// The other exercise of the superset (not circuit) the exercise at `index` is in, if any.
    static func partner(of index: Int, in keys: [String?]) -> Int? {
        guard let run = run(containing: index, in: keys), !isCircuit(run) else { return nil }
        return run.first { $0 != index }
    }

    /// Where a group goes after a set at `index` is logged: on to the next exercise of the round
    /// that still has sets, or, once the round is done, back to its first exercise that does
    /// (`endsRound`, so the rest comes now). Nil when the exercise stands alone or its whole
    /// group is done. `complete` already counts the set just logged.
    static func next(after index: Int, keys: [String?], complete: [Bool]) -> (index: Int, endsRound: Bool)? {
        guard let run = run(containing: index, in: keys) else { return nil }
        if let later = run.first(where: { $0 > index && !complete[$0] }) { return (later, false) }
        if let first = run.first(where: { !complete[$0] }) { return (first, true) }
        return nil
    }

    /// Keys a workout can store: lone keys cleared, and a key reused by two separate groups made
    /// unique, so every group is exactly the neighbours the person sees together.
    static func normalized(_ keys: [String?]) -> [String?] {
        var result = [String?](repeating: nil, count: keys.count)
        var used: Set<String> = []
        for run in runs(keys) {
            let existing = keys[run.lowerBound] ?? ""
            let key = used.insert(existing).inserted ? existing : UUID().uuidString
            used.insert(key)
            for index in run { result[index] = key }
        }
        return result
    }
}
