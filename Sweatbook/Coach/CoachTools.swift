import Foundation
import SwiftData

/// The tools Coach can use. All read the person's data except `propose_workout`, which only
/// shows a draft (nothing is written until the person taps Save or Start), and `set_title`,
/// which names the conversation.
enum CoachTools {
    nonisolated static let proposeWorkoutName = "propose_workout"

    static func all(context: ModelContext, conversation: PersistentIdentifier) -> [any ClaudeTool] {
        [
            ProfileTool(context: context),
            ExercisesTool(context: context),
            EquipmentTool(context: context),
            WorkoutsTool(context: context),
            PlanTool(context: context),
            HistoryTool(context: context),
            ProposeWorkoutTool(context: context),
            TitleTool(context: context, conversation: conversation),
        ]
    }

    static func encode(_ value: JSONValue) -> String {
        String(decoding: (try? JSONValue.makeEncoder().encode(value)) ?? Data(), as: UTF8.self)
    }

    static func profile(in context: ModelContext) -> UserProfile? {
        try? context.fetch(FetchDescriptor<UserProfile>()).first
    }

    /// "2026-11-19" in the person's time zone, so an evening session isn't reported as the next day.
    static func dayFormat(calendar: Calendar) -> Date.ISO8601FormatStyle {
        Date.ISO8601FormatStyle(timeZone: calendar.timeZone).year().month().day()
    }

    /// Each exercise in a session with its logged sets, in the order they were done.
    static func loggedExercises(in session: WorkoutSession, unit: WeightUnit) -> [JSONValue] {
        Dictionary(grouping: session.sets) { $0.entry?.persistentModelID }.values
            .compactMap { sets -> (position: Int, value: JSONValue)? in
                let ordered = sets.sorted { $0.index < $1.index }
                guard let entry = ordered.first?.entry else { return nil }
                let values = ordered.map { JSONValue.string($0.value.formatted(entry.tracking, unit: unit)) }
                return (entry.position, ["name": .string(entry.name), "sets": .array(values)])
            }
            .sorted { $0.position < $1.position }
            .map(\.value)
    }

    /// The plan day by day, built by `Planner` exactly as the Plan screen shows it: what was done,
    /// what is planned, and what was planned and missed. Without this Coach only sees finished
    /// sessions and weekly repeats, and can't answer "what's on tomorrow?".
    static func plan(from start: Date, days: Int, unit: WeightUnit, in context: ModelContext,
                     now: Date = .now, calendar: Calendar = .current) -> JSONValue {
        let first = calendar.startOfDay(for: start)
        let end = calendar.date(byAdding: .day, value: days, to: first) ?? first
        let workouts = (try? context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { !$0.isArchived }))) ?? []
        let scheduled = (try? context.fetch(FetchDescriptor<ScheduledWorkout>(
            predicate: #Predicate { $0.date >= first && $0.date < end }
        ))) ?? []
        let skipped = (try? context.fetch(FetchDescriptor<SkippedOccurrence>(
            predicate: #Predicate { $0.date >= first && $0.date < end }
        ))) ?? []
        let sessions = (try? context.fetch(FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.startedAt >= first && $0.startedAt < end }
        ))) ?? []
        let dayFormat = dayFormat(calendar: calendar)
        var weekdayFormat = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday(.wide)
        weekdayFormat.locale = Locale(identifier: "en_US_POSIX")

        let rows: [JSONValue] = (0..<days).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: first) else { return nil }
            let items = Planner.items(on: day, workouts: workouts, scheduled: scheduled, sessions: sessions,
                                      skipped: skipped, now: now, calendar: calendar)
            return [
                "date": .string(day.formatted(dayFormat)),
                "weekday": .string(day.formatted(weekdayFormat)),
                "workouts": .array(items.map { planEntry($0, unit: unit) }),
            ]
        }
        return [
            "today": .string(now.formatted(dayFormat)),
            "days": .array(rows),
            "weight_unit": .string(unit.symbol),
        ]
    }

    /// A workout's (or single exercise's) exercises as Coach reads them: each one's target, and
    /// each set when the sets differ, so Coach sees the drops, pyramids, supersets and notes it or
    /// the person set up.
    static func exercises(of entries: [WorkoutExercise], unit: WeightUnit) -> JSONValue {
        let keys = entries.map(\.groupKey)
        return .array(entries.enumerated().map { index, entry in
            var object: [String: JSONValue] = ["name": .string(entry.name), "target": .string(entry.targetLabel(unit: unit))]
            let sets = entry.setTargets
            if !SetPlan.isUniform(sets) {
                object["sets"] = .array(sets.map { set in
                    .string([set.tag, set.valueText(tracking: entry.tracking, unit: unit)].compactMap(\.self).joined(separator: " "))
                })
            }
            if !entry.note.isEmpty { object["note"] = .string(entry.note) }
            if let group = ExerciseGroups.label(at: index, in: keys) { object["group"] = .string(group.title) }
            return .object(object)
        })
    }

    private static func planEntry(_ item: PlanItem, unit: WeightUnit) -> JSONValue {
        var entry: [String: JSONValue] = [
            "workout": .string(item.name),
            "type": .string(item.type.rawValue),
            "status": .string(item.status),
        ]
        if item.subject.workout == nil { entry["single_exercise"] = .bool(true) }
        if let session = item.session {
            entry["logged"] = .array(loggedExercises(in: session, unit: unit))
        } else {
            entry["exercises"] = exercises(of: item.subject.entries, unit: unit)
        }
        return .object(entry)
    }
}

private extension PlanItem {
    /// Words Claude reads unambiguously; `.skipped` means missed here, not taken off the plan.
    var status: String {
        switch state {
        case .done: "done"
        case .today: "planned for today, not done yet"
        case .planned: "planned"
        case .skipped: "missed"
        }
    }
}

// MARK: - Read tools

private struct ProfileTool: ClaudeTool {
    let context: ModelContext
    let name = "get_profile"
    let description = """
        The person's name, training goals, age, gender, height, body weight (in weight_unit), units and \
        default rest (0 means no rest). Age, gender, height and body weight are null when not given. \
        Call this before planning anything.
        """
    let inputSchema: JSONValue = ["type": "object", "properties": [:]]

    func run(input: JSONValue) async throws -> String {
        let profile = CoachTools.profile(in: context)
        let unit = profile?.unit ?? .pounds
        return CoachTools.encode([
            "name": .string(profile?.name ?? ""),
            "goals": .string(profile?.goals ?? ""),
            "age": profile?.ageYears.map { .integer($0) } ?? .null,
            "gender": profile?.gender.map { .string($0.rawValue) } ?? .null,
            "height": profile?.heightCentimeters.map { .string(Format.height(centimeters: $0, unit: unit)) } ?? .null,
            "body_weight": profile?.bodyWeightKilograms.map { .number(unit.displayWeight(fromKilograms: $0)) } ?? .null,
            "weight_unit": .string(unit.symbol),
            "distance_unit": .string(unit.distanceSymbol),
            "default_rest_seconds": .integer(profile?.defaultRestSeconds ?? 120),
        ])
    }
}

private struct ExercisesTool: ClaudeTool {
    let context: ModelContext
    let name = "list_exercises"
    let description = """
        Exercises in the person's library, with the exercise_key to use in propose_workout. \
        Filter by muscle_group (a key such as quads, chest, cardio) and set available_only to true \
        to keep only what their gym has.
        """
    let inputSchema: JSONValue = [
        "type": "object",
        "properties": [
            "muscle_group": ["type": "string", "description": "Muscle group key, e.g. quads, lats, side-delts, cardio, mobility."],
            "available_only": ["type": "boolean", "description": "Only exercises their equipment allows."],
        ],
    ]

    func run(input: JSONValue) async throws -> String {
        let group = input["muscle_group"]?.stringValue
        let exercises = (try? context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { !$0.isArchived },
                                                                      sortBy: [SortDescriptor(\.name)]))) ?? []
        let filter = EquipmentFilter(equipment: (try? context.fetch(FetchDescriptor<Equipment>())) ?? [])
        let availableOnly = input["available_only"]?.boolValue ?? false
        let rows: [JSONValue] = exercises
            .filter { group == nil || $0.muscleGroup?.key == group }
            .filter { !availableOnly || filter.isAvailable($0) }
            .map { exercise in
                [
                    "exercise_key": .string(exercise.key),
                    "name": .string(exercise.name),
                    "muscle_group": .string(exercise.muscleGroup?.key ?? ""),
                    "equipment": .string(exercise.equipment?.name ?? exercise.equipmentKind.rawValue),
                    "tracking": .string(exercise.tracking.rawValue),
                ]
            }
        let groups = (try? context.fetch(FetchDescriptor<MuscleGroup>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
        return CoachTools.encode([
            "muscle_groups": .array(groups.map { .string($0.key) }),
            "exercises": .array(rows),
        ])
    }
}

private struct EquipmentTool: ClaudeTool {
    let context: ModelContext
    let name = "list_equipment"
    let description = "What the person's gym has, and whether each item is available. Empty means they haven't said."
    let inputSchema: JSONValue = ["type": "object", "properties": [:]]

    func run(input: JSONValue) async throws -> String {
        let items = (try? context.fetch(FetchDescriptor<Equipment>(sortBy: [SortDescriptor(\.name)]))) ?? []
        return CoachTools.encode(.array(items.map {
            ["name": .string($0.name), "kind": .string($0.category.rawValue), "available": .bool($0.isAvailable)]
        }))
    }
}

private struct WorkoutsTool: ClaudeTool {
    let context: ModelContext
    let name = "list_workouts"
    let description = """
        The person's saved workouts with their exercises, targets and the weekdays they repeat on. \
        For what is on a given day, including one-off and single-exercise plans, use get_plan.
        """
    let inputSchema: JSONValue = ["type": "object", "properties": [:]]

    func run(input: JSONValue) async throws -> String {
        let unit = CoachTools.profile(in: context)?.unit ?? .pounds
        let workouts = (try? context.fetch(FetchDescriptor<Workout>(
            predicate: #Predicate { $0.isSaved && !$0.isArchived }, sortBy: [SortDescriptor(\.name)]
        ))) ?? []
        return CoachTools.encode(.array(workouts.map { workout in
            [
                "name": .string(workout.name),
                "type": .string(workout.type.rawValue),
                "repeats_on": .string(workout.repeatLabel() ?? "not scheduled"),
                "exercises": CoachTools.exercises(of: workout.templateEntries, unit: unit),
            ]
        }))
    }
}

private struct HistoryTool: ClaudeTool {
    let context: ModelContext
    let name = "recent_history"
    let description = """
        Finished sessions in the last `days` days (default 28): date, workout (the exercise's name for \
        a single exercise done on its own), and each exercise's logged sets.
        """
    let inputSchema: JSONValue = [
        "type": "object",
        "properties": ["days": ["type": "integer", "description": "How far back to look, 1–365."]],
    ]

    func run(input: JSONValue) async throws -> String {
        let days = min(365, max(1, input["days"]?.intValue ?? 28))
        let since = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .distantPast
        let unit = CoachTools.profile(in: context)?.unit ?? .pounds
        let sessions = (try? context.fetch(FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.startedAt >= since && $0.endedAt != nil },
            sortBy: [SortDescriptor(\.startedAt)]
        ))) ?? []
        let dayFormat = CoachTools.dayFormat(calendar: .current)
        return CoachTools.encode([
            "sessions": .array(sessions.map { session in
                [
                    "date": .string(session.startedAt.formatted(dayFormat)),
                    "workout": .string(session.name),
                    "type": .string(session.type.rawValue),
                    "exercises": .array(CoachTools.loggedExercises(in: session, unit: unit)),
                ]
            }),
            "weight_unit": .string(unit.symbol),
        ])
    }
}

private struct PlanTool: ClaudeTool {
    let context: ModelContext
    let name = "get_plan"
    let description = """
        The person's plan day by day, as their Plan screen shows it: every workout or single exercise \
        on each day with its status (done, planned for today, planned, missed). Planned ones list \
        exercises and targets; done ones list the logged sets. A single exercise planned or done on \
        its own, not as a workout, has single_exercise true and its exercise's name as workout. \
        Covers one-off plans and weekly repeats. \
        Use it for anything about today, tomorrow, this week or upcoming sessions. Defaults to this \
        week and next.
        """
    let inputSchema: JSONValue = [
        "type": "object",
        "properties": [
            "start": ["type": "string", "description": "First day, YYYY-MM-DD. Defaults to the start of this week."],
            "days": ["type": "integer", "description": "How many days from start, 1–62. Defaults to 14."],
        ],
    ]

    func run(input: JSONValue) async throws -> String {
        let profile = CoachTools.profile(in: context)
        let calendar = UserProfile.calendar(for: profile)
        let now = Date.now
        let start = try input["start"]?.stringValue.map { text in
            do { return try Date(text, strategy: CoachTools.dayFormat(calendar: calendar)) }
            catch { throw InvalidPlanStart(text: text) }
        } ?? calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let days = min(62, max(1, input["days"]?.intValue ?? 14))
        let unit = profile?.unit ?? .pounds
        return CoachTools.encode(CoachTools.plan(from: start, days: days, unit: unit, in: context, now: now, calendar: calendar))
    }
}

/// Reported back to Claude as a failed tool call so it can retry with a valid date.
private struct InvalidPlanStart: LocalizedError {
    let text: String
    var errorDescription: String? { "start must be a date like 2026-11-19, got \"\(text)\"." }
}

// MARK: - Draft tool

private struct ProposeWorkoutTool: ClaudeTool {
    let context: ModelContext
    let name = CoachTools.proposeWorkoutName
    let description = """
        Show the person a workout draft as a card they can save or start. Use it whenever you \
        suggest a workout. Every exercise_key must come from list_exercises. Weights are in the \
        person's weight unit and distances in their distance unit (see get_profile).

        Write the workout exactly as a coach would program it, with the technique the person asked \
        for; never flatten it into straight sets:
        - Straight sets (every set alike): `sets` with reps, weight, seconds or distance.
        - Sets that differ: `set_plan`, one object per set in order. A set leaves out what matches the \
        exercise's own reps, weight, seconds or distance. Use it for warm-up sets (type warm_up), \
        ramping and pyramids (reps and weight change set by set), a top set with back-off sets, \
        wave loading, 5/3/1-style sets, intervals and anything else that varies.
        - Drop sets: a working set, then each drop as its own set of type drop with a lower weight, \
        right after it. A drop already has no rest before it. Several drop sets are several such runs.
        - AMRAP or to-failure sets: type amrap; reps, if given, is the target to beat.
        - Rep ranges: reps is the bottom, reps_max the top (8 to 12).
        - Rest-pause and cluster sets: same weight, short rest_seconds on the set before (10 to 20).
        - Supersets (two exercises), giant sets and circuits (three or more): the same `group` on \
        neighbouring exercises; they are done a set of each in turn, with no rest inside a round and \
        the rest after the round. Rounds are the number of sets.
        - Tempo, RPE, RIR, %1RM, "each side", pauses and cues: `note` on the exercise, or on a set.
        Leave rest_seconds on the exercise out unless the person asks for specific rest in this \
        request (0 means no rest): otherwise their default rest from get_profile applies. Set-level \
        rest_seconds is for the technique itself (rest-pause, clusters, intervals).
        If a request still can't be written this way, propose the closest version and say plainly \
        what differs.
        """
    let inputSchema: JSONValue = [
        "type": "object",
        "properties": [
            "name": ["type": "string", "description": "Short title, sentence case, e.g. \"Upper push\"."],
            "type": ["type": "string", "enum": ["strength", "cardio", "mobility"]],
            "why": ["type": "string", "description": "One or two sentences on why this fits them."],
            "exercises": [
                "type": "array",
                "description": """
                    In the order they are done, as a trainer would sequence them: warm-up, power, \
                    heavy compound lifts (big muscles first), accessories, isolation, core and conditioning last.
                    """,
                "items": [
                    "type": "object",
                    "properties": [
                        "exercise_key": ["type": "string"],
                        "sets": ["type": "integer", "description": "Number of straight sets. Leave out when giving set_plan."],
                        "reps": ["type": "integer"],
                        "reps_max": ["type": "integer", "description": "Top of a rep range; reps is the bottom."],
                        "weight": ["type": "number"],
                        "seconds": ["type": "integer"],
                        "distance": ["type": "number"],
                        "set_plan": [
                            "type": "array",
                            "description": .string("One object per set, in order, when the sets differ (1 to \(SetPlan.maxSets) sets)."),
                            "items": [
                                "type": "object",
                                "properties": [
                                    "type": ["type": "string", "enum": .array(SetTarget.Kind.allCases.map { .string($0.rawValue) })],
                                    "reps": ["type": "integer"],
                                    "reps_max": ["type": "integer"],
                                    "weight": ["type": "number"],
                                    "seconds": ["type": "integer"],
                                    "distance": ["type": "number"],
                                    "rest_seconds": ["type": "integer", "description": "Rest after this set, when the technique sets it."],
                                    "note": ["type": "string", "description": "Short, e.g. \"RPE 9\", \"Top set\"."],
                                ],
                            ],
                        ],
                        "group": ["type": "string", "description": "Same value on neighbouring exercises done as a superset (two) or circuit (three or more), e.g. \"A\"."],
                        "note": ["type": "string", "description": "Short, e.g. \"3-1-1 tempo\", \"RPE 8\", \"each side\"."],
                        "rest_seconds": ["type": "integer", "description": "Only when the person asked for specific rest."],
                    ],
                    "required": ["exercise_key"],
                ],
            ],
        ],
        "required": ["name", "type", "exercises"],
    ]

    func run(input: JSONValue) async throws -> String {
        let keys = Set(((try? context.fetch(FetchDescriptor<Exercise>())) ?? []).map(\.key))
        let unit = CoachTools.profile(in: context)?.unit ?? .pounds
        do {
            let proposal = try WorkoutProposal.parse(input, unit: unit, knownKeys: keys)
            return "Shown to the person as a draft card with \(proposal.items.count) exercises. They can save, start or ask for changes."
        } catch .invalid(let reason) {
            throw ProposalRejected(reason: reason)
        }
    }
}

/// Reported back to Claude as a failed tool call so it can correct the draft.
struct ProposalRejected: LocalizedError {
    let reason: String
    var errorDescription: String? { reason }
}

// MARK: - Title tool

/// Names the conversation from Coach's first reply, so History shows what it was about rather
/// than the first line the person typed. Later calls are refused, so the title never changes
/// under the person once they've seen it.
struct TitleTool: ClaudeTool {
    let context: ModelContext
    let conversation: PersistentIdentifier
    let name = "set_title"
    let description = """
        Name this conversation for the person's History list. Call it once, in your first reply, \
        alongside your first other tool calls. It can't be changed later.
        """
    let inputSchema: JSONValue = [
        "type": "object",
        "properties": [
            "title": ["type": "string", "description": "2 to 5 words, sentence case, no punctuation, e.g. \"Push day with dumbbells\"."],
        ],
        "required": ["title"],
    ]

    func run(input: JSONValue) async throws -> String {
        let title = CoachPrompt.title(for: input["title"]?.stringValue ?? "")
        guard !title.isEmpty else { throw TitleRejected.empty }
        guard let stored = context.model(for: conversation) as? CoachConversation else { throw TitleRejected.missing }
        // The transcript is first saved when the first reply finishes, so a saved one means
        // this isn't the first reply any more.
        guard stored.snapshotData == nil else { throw TitleRejected.alreadyNamed }
        stored.title = title
        context.saveReportingFailure()
        return "Titled \"\(title)\"."
    }
}

/// Reported back to Claude as a failed tool call.
private enum TitleRejected: LocalizedError {
    case empty, missing, alreadyNamed

    var errorDescription: String? {
        switch self {
        case .empty: "title must not be empty."
        case .missing: "This conversation no longer exists."
        case .alreadyNamed: "This conversation already has a title; carry on without one."
        }
    }
}
