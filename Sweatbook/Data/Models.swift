import Foundation
import SwiftData

// MARK: - Profile

/// The person using the app, plus their preferences. Exactly one row exists (created at first launch).
@Model
final class UserProfile {
    var name: String = ""
    var goals: String = ""
    @Attribute(.externalStorage) var photoData: Data?
    /// Optional body details, for Coach. Height in centimeters and weight in kilograms, whatever the unit.
    var ageYears: Int?
    /// A `Gender` raw value, or empty when not given.
    var genderRaw: String = ""
    var heightCentimeters: Double?
    var bodyWeightKilograms: Double?
    var unitRaw: String = WeightUnit.pounds.rawValue
    var defaultRestSeconds: Int = 120
    /// `Calendar` weekday number the week starts on, 1 (Sunday) through 7 (Saturday).
    var firstWeekday: Int = 2

    var coachProviderRaw: String = CoachProvider.bedrock.rawValue
    var coachModelRaw: String = CoachModelChoice.sonnet.rawValue
    var coachEffortRaw: String = ClaudeEffort.medium.rawValue
    var coachMaxTokens: Int = CoachSettings.defaultMaxTokens

    init() {}

    /// The calendar every weekly view reads weeks through (Plan, volume per week, repeat days,
    /// Coach), so they all start on the day picked in Settings. Monday until a profile exists.
    static func calendar(for profile: UserProfile?) -> Calendar {
        var calendar = Calendar.current
        calendar.firstWeekday = profile?.firstWeekday ?? 2
        return calendar
    }

    var unit: WeightUnit {
        get { WeightUnit(rawValue: unitRaw) ?? .pounds }
        set { unitRaw = newValue.rawValue }
    }

    var gender: Gender? {
        get { Gender(rawValue: genderRaw) }
        set { genderRaw = newValue?.rawValue ?? "" }
    }

    var coachSettings: CoachSettings {
        get {
            CoachSettings(
                provider: CoachProvider(rawValue: coachProviderRaw) ?? .bedrock,
                model: CoachModelChoice(rawValue: coachModelRaw) ?? .sonnet,
                effort: ClaudeEffort(rawValue: coachEffortRaw) ?? .medium,
                maxTokens: coachMaxTokens
            )
        }
        set {
            coachProviderRaw = newValue.provider.rawValue
            coachModelRaw = newValue.model.rawValue
            coachEffortRaw = newValue.effort.rawValue
            coachMaxTokens = newValue.maxTokens
        }
    }
}

// MARK: - Library

/// A muscle group from the fixed, seeded list. People can't add or edit these.
@Model
final class MuscleGroup {
    #Unique<MuscleGroup>([\.key])

    var key: String
    var name: String
    var regionRaw: String
    var sortOrder: Int

    @Relationship(inverse: \Exercise.muscleGroup) var exercises: [Exercise] = []

    init(key: String, name: String, region: MuscleRegion, sortOrder: Int) {
        self.key = key
        self.name = name
        self.regionRaw = region.rawValue
        self.sortOrder = sortOrder
    }

    var region: MuscleRegion { MuscleRegion(rawValue: regionRaw) ?? .upperBody }
}

/// A library exercise. Built-in ones carry a stable seed key; custom ones get a UUID key.
@Model
final class Exercise {
    #Unique<Exercise>([\.key])

    var key: String
    var name: String
    var muscleGroup: MuscleGroup?
    var equipmentKindRaw: String
    /// A specific item from the person's gym, when they picked one.
    var equipment: Equipment?
    var trackingRaw: String
    /// Overrides the profile's default rest when set.
    var defaultRestSeconds: Int?
    var isCustom: Bool
    /// Deleted exercises are archived so workouts and history that use them keep working.
    var isArchived: Bool = false
    var createdAt: Date

    @Relationship(inverse: \WorkoutExercise.exercise) var workoutEntries: [WorkoutExercise] = []
    /// Every set ever logged of this exercise, in any workout or on its own: its one history.
    /// Screens filter it by where it's looked at (`History`).
    @Relationship(deleteRule: .nullify, inverse: \LoggedSet.exercise) var loggedSets: [LoggedSet] = []

    init(
        key: String = UUID().uuidString,
        name: String,
        muscleGroup: MuscleGroup?,
        equipmentKind: EquipmentKind,
        tracking: TrackingType,
        defaultRestSeconds: Int? = nil,
        isCustom: Bool = true,
        createdAt: Date = .now
    ) {
        self.key = key
        self.name = name
        self.muscleGroup = muscleGroup
        self.equipmentKindRaw = equipmentKind.rawValue
        self.trackingRaw = tracking.rawValue
        self.defaultRestSeconds = defaultRestSeconds
        self.isCustom = isCustom
        self.createdAt = createdAt
    }

    var equipmentKind: EquipmentKind {
        get { EquipmentKind(rawValue: equipmentKindRaw) ?? .other }
        set { equipmentKindRaw = newValue.rawValue }
    }

    var tracking: TrackingType {
        get { TrackingType(rawValue: trackingRaw) ?? .weightReps }
        set { trackingRaw = newValue.rawValue }
    }
}

/// Something in the person's gym. The table starts empty; with no rows, nothing is filtered.
@Model
final class Equipment {
    var name: String
    var categoryRaw: String
    var isAvailable: Bool = true
    var createdAt: Date

    @Relationship(deleteRule: .nullify, inverse: \Exercise.equipment) var exercises: [Exercise] = []

    init(name: String, category: EquipmentCategory, createdAt: Date = .now) {
        self.name = name
        self.categoryRaw = category.rawValue
        self.createdAt = createdAt
    }

    var category: EquipmentCategory {
        get { EquipmentCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }
}

// MARK: - Workouts

@Model
final class WorkoutFolder {
    var name: String
    var createdAt: Date

    @Relationship(deleteRule: .nullify, inverse: \Workout.folder) var workouts: [Workout] = []

    init(name: String, createdAt: Date = .now) {
        self.name = name
        self.createdAt = createdAt
    }
}

/// A workout template: an ordered list of exercises with targets, optionally repeating weekly.
@Model
final class Workout {
    var name: String
    var typeRaw: String
    var folder: WorkoutFolder?
    /// Place within its folder (or No folder), lowest first; ties fall back to the name. Set by
    /// `WorkoutOrder`, which renumbers the whole folder on every move.
    var folderPosition: Int = 0
    /// `Calendar` weekday numbers (1 = Sunday … 7 = Saturday) the workout repeats on.
    var repeatWeekdays: [Int] = []
    /// A one-off workout started from a Coach draft stays unsaved (hidden from lists) until saved.
    /// A single exercise is never a workout; it's planned and done on its own.
    var isSaved: Bool
    /// Deleted workouts are archived so their sessions stay in history and stats.
    var isArchived: Bool = false
    var createdAt: Date

    @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.workout) var entries: [WorkoutExercise] = []
    @Relationship(deleteRule: .cascade, inverse: \ScheduledWorkout.workout) var scheduledDates: [ScheduledWorkout] = []
    @Relationship(deleteRule: .cascade, inverse: \WorkoutSession.workout) var sessions: [WorkoutSession] = []
    /// Sets logged in this workout's sessions, for the workout's own view of an exercise's history.
    /// The sets themselves go with the sessions.
    @Relationship(deleteRule: .nullify, inverse: \LoggedSet.workout) var loggedSets: [LoggedSet] = []

    init(name: String, type: WorkoutType, isSaved: Bool = true, createdAt: Date = .now) {
        self.name = name
        self.typeRaw = type.rawValue
        self.isSaved = isSaved
        self.createdAt = createdAt
    }

    var type: WorkoutType {
        get { WorkoutType(rawValue: typeRaw) ?? .strength }
        set { typeRaw = newValue.rawValue }
    }

    /// The exercises that make up the workout, in order: excludes removed ones and ones added to a
    /// single session only.
    var templateEntries: [WorkoutExercise] {
        entries.filter { !$0.isRemoved && $0.sessionOnly == nil }.sorted { $0.position < $1.position }
    }
}

/// One exercise with its targets: in a workout, added to one session only, or planned on its own
/// (`plannedOn`). History belongs to the exercise, not to this entry (`Exercise.loggedSets`).
@Model
final class WorkoutExercise {
    var workout: Workout?
    var exercise: Exercise?
    var position: Int
    var targetSets: Int
    var targetReps: Int?
    var targetWeightKilograms: Double?
    var targetSeconds: Int?
    var targetMeters: Double?
    var restSeconds: Int?
    /// Removed entries are kept so the sessions that logged them still list them; re-adding the
    /// same exercise to the workout restores the entry.
    var isRemoved: Bool = false
    /// Set when the exercise was added to one session only, not to a workout. A single exercise's
    /// session holds its exercise this way.
    var sessionOnly: WorkoutSession?
    /// The plan row of a single exercise planned on its own, which owns this entry.
    var plannedOn: ScheduledWorkout?
    /// Each set's own target, encoded, when the sets differ (drop sets, pyramids, warm-ups); nil
    /// when every set is the `target…` values above. Read and write it through `setTargets`.
    /// Stored as data rather than a relationship so the sets of a list row decode in one step.
    var setTargetsData: Data?
    /// Neighbouring entries with the same key are done together as a superset or circuit (`ExerciseGroups`),
    /// alternating sets. Nil for an exercise done on its own.
    var groupKey: String?
    /// Tempo, effort or cues for the exercise ("3-1-1 tempo", "RPE 8", "each side").
    var note: String = ""

    @Relationship(deleteRule: .cascade, inverse: \LoggedSet.entry) var loggedSets: [LoggedSet] = []

    init(
        exercise: Exercise,
        position: Int,
        targetSets: Int = 3,
        targetReps: Int? = 10,
        targetWeightKilograms: Double? = nil,
        targetSeconds: Int? = nil,
        targetMeters: Double? = nil
    ) {
        self.exercise = exercise
        self.position = position
        self.targetSets = targetSets
        self.targetReps = targetReps
        self.targetWeightKilograms = targetWeightKilograms
        self.targetSeconds = targetSeconds
        self.targetMeters = targetMeters
    }

    var tracking: TrackingType { exercise?.tracking ?? .weightReps }
    var name: String { exercise?.name ?? String(localized: "Exercise") }
}

/// A workout, or a single exercise on its own, planned for one specific day, in addition to any
/// weekly repeat. Exactly one of `workout` and `entry` is set.
@Model
final class ScheduledWorkout {
    var workout: Workout?
    /// The single exercise planned, with its targets, when this isn't a workout.
    @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.plannedOn) var entry: WorkoutExercise?
    /// Start of the planned day.
    var date: Date
    var createdAt: Date

    init(workout: Workout, date: Date, createdAt: Date = .now) {
        self.workout = workout
        self.date = date
        self.createdAt = createdAt
    }

    init(entry: WorkoutExercise, date: Date, createdAt: Date = .now) {
        self.entry = entry
        self.date = date
        self.createdAt = createdAt
    }
}

/// One day a repeating workout is taken off the plan, while its other weeks stay.
///
/// It refers to its workout by stored identifier, not a relationship, for the reason given on
/// `SessionState`. `Planner` deletes the rows when the workout stops repeating.
@Model
final class SkippedOccurrence {
    /// The workout's identifier as `StoredIdentifier.key`.
    var workoutKey: Data
    /// Start of the skipped day.
    var date: Date

    init(workoutID: PersistentIdentifier, date: Date) {
        self.workoutKey = StoredIdentifier.key(workoutID)
        self.date = date
    }
}

// MARK: - History

/// One time a workout, or a single exercise on its own, was performed. In progress while
/// `endedAt` is nil, so a live session survives the app being closed.
@Model
final class WorkoutSession {
    /// The workout done; nil for a single exercise, whose exercise is in `sessionOnlyEntries`.
    var workout: Workout?
    var startedAt: Date
    var endedAt: Date?
    /// Position of the exercise on screen, restored on relaunch.
    var currentPosition: Int = 0
    /// When the running rest timer ends, so it survives backgrounding.
    var restEndsAt: Date?

    @Relationship(deleteRule: .cascade, inverse: \LoggedSet.session) var sets: [LoggedSet] = []
    @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.sessionOnly) var sessionOnlyEntries: [WorkoutExercise] = []

    init(workout: Workout?, startedAt: Date = .now) {
        self.workout = workout
        self.startedAt = startedAt
    }

    var isFinished: Bool { endedAt != nil }
}

/// One logged set: a record in its exercise's history. Which fields are set depends on the
/// exercise's tracking type.
@Model
final class LoggedSet {
    var session: WorkoutSession?
    /// The entry it was logged against in its session, for the session's own order and targets.
    var entry: WorkoutExercise?
    /// Whose history this is. Set from the entry when logged; optional only so version 7 stores
    /// migrate, after which `HistoryBackfill` fills it in.
    var exercise: Exercise?
    /// The workout it was done in, so a workout can show its own history; nil for a single exercise.
    var workout: Workout?
    var index: Int
    var weightKilograms: Double?
    var reps: Int?
    var seconds: Int?
    var meters: Double?
    var loggedAt: Date

    init(
        session: WorkoutSession,
        entry: WorkoutExercise,
        index: Int,
        weightKilograms: Double? = nil,
        reps: Int? = nil,
        seconds: Int? = nil,
        meters: Double? = nil,
        loggedAt: Date = .now
    ) {
        self.session = session
        self.entry = entry
        self.exercise = entry.exercise
        self.workout = session.workout
        self.index = index
        self.weightKilograms = weightKilograms
        self.reps = reps
        self.seconds = seconds
        self.meters = meters
        self.loggedAt = loggedAt
    }

    /// Weight lifted × reps, for volume totals.
    var volumeKilograms: Double { (weightKilograms ?? 0) * Double(reps ?? 0) }
}

/// What the live screen tracks for one session beyond its sets: the stopwatch, the chosen rest
/// length and set counts changed with Add / Remove set.
///
/// It refers to its session by stored identifier, not a relationship. With a relationship from
/// these models to `WorkoutSession` or `WorkoutExercise` (classes every schema version shares),
/// migrating a version 3 store crashed at launch with "Duplicate version checksums detected", so
/// versions 3 and 4 must have looked identical to Core Data. `SessionActions` deletes the row with
/// its session.
@Model
final class SessionState {
    /// The session's identifier as `StoredIdentifier.key`. Only saved (permanent) identifiers are stored.
    var sessionKey: Data
    /// Stopwatch time banked by earlier runs, up to the last pause.
    var elapsedBeforePause: TimeInterval = 0
    /// When the stopwatch last started; nil while paused or not yet begun.
    var runningSince: Date?
    /// Rest length picked for this session; each exercise's own rest applies until one is picked.
    var restSeconds: Int?
    /// Length of the rest counting down now, for its progress line.
    var runningRestSeconds: Int = 0

    @Relationship(deleteRule: .cascade, inverse: \SessionSetCount.state) var setCounts: [SessionSetCount] = []

    init(sessionID: PersistentIdentifier) {
        self.sessionKey = StoredIdentifier.key(sessionID)
    }

    /// Matches the state of one session, for fetches and `@Query`.
    static func belonging(to sessionID: PersistentIdentifier) -> Predicate<SessionState> {
        let key = StoredIdentifier.key(sessionID)
        return #Predicate { $0.sessionKey == key }
    }

    var stopwatch: Stopwatch {
        get { Stopwatch(elapsedBeforePause: elapsedBeforePause, runningSince: runningSince) }
        set {
            elapsedBeforePause = newValue.elapsedBeforePause
            runningSince = newValue.runningSince
        }
    }

    /// Sets planned for `entry` this session, when changed from the workout's target.
    func setCount(for entry: WorkoutExercise) -> Int? {
        let key = StoredIdentifier.key(entry.persistentModelID)
        return setCounts.first { $0.entryKey == key }?.count
    }
}

/// How many sets one exercise has in one session, after Add / Remove set. Refers to the exercise
/// by identifier for the same reason `SessionState` does.
@Model
final class SessionSetCount {
    var state: SessionState?
    var entryKey: Data
    var count: Int

    init(entryID: PersistentIdentifier, count: Int) {
        self.entryKey = StoredIdentifier.key(entryID)
        self.count = count
    }
}

/// A `PersistentIdentifier` as stored data, for models that must not hold a relationship.
/// Keys are compared byte for byte: a decoded identifier doesn't reliably equal the live one.
nonisolated enum StoredIdentifier {
    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return encoder
    }()

    static func key(_ id: PersistentIdentifier) -> Data {
        (try? encoder.encode(id)) ?? Data()
    }
}

// MARK: - Coach

/// One Coach chat. The transcript is stored exactly as the API returned it so the conversation
/// can resume; the system prompt is frozen at creation for the same reason.
@Model
final class CoachConversation {
    var title: String
    var kindRaw: String
    var createdAt: Date
    var updatedAt: Date
    var systemPrompt: String
    /// Encoded `ClaudeAgent.Snapshot`.
    var snapshotData: Data?
    var messageCount: Int = 0
    /// Set when the person archives the chat: hidden from History, kept so its usage still counts.
    var archivedAt: Date?

    init(title: String, kind: CoachConversationKind, systemPrompt: String, createdAt: Date = .now) {
        self.title = title
        self.kindRaw = kind.rawValue
        self.createdAt = createdAt
        self.updatedAt = createdAt
        self.systemPrompt = systemPrompt
    }

    var kind: CoachConversationKind {
        get { CoachConversationKind(rawValue: kindRaw) ?? .question }
        set { kindRaw = newValue.rawValue }
    }
}

/// Tokens used by one Coach request, and the prices it was billed at, for the usage panel.
///
/// Prices are stored rather than looked up so past usage keeps the cost it had when it
/// happened, whatever later changes to `CoachPricing`'s rate card.
@Model
final class CoachUsageRecord {
    var date: Date
    var model: String
    var inputTokens: Int
    var outputTokens: Int
    var cacheReadTokens: Int
    var cacheWriteTokens: Int
    /// Dollars per million tokens. The defaults exist only so stores from before prices were
    /// stored can migrate; the migration then fills in real prices.
    var inputPrice: Double = 0
    var outputPrice: Double = 0
    var cacheReadPrice: Double = 0
    var cacheWritePrice: Double = 0

    /// - Parameter rates: The prices this request was billed at; the current rate card when nil.
    init(date: Date = .now, model: String, usage: ClaudeUsage, rates: CoachPricing.Rates? = nil) {
        self.date = date
        self.model = model
        self.inputTokens = usage.inputTokens
        self.outputTokens = usage.outputTokens
        self.cacheReadTokens = usage.cacheReadInputTokens
        self.cacheWriteTokens = usage.cacheCreationInputTokens
        self.rates = rates ?? CoachPricing.rates(for: model, usage: usage)
    }

    var usage: ClaudeUsage {
        ClaudeUsage(
            inputTokens: inputTokens,
            outputTokens: outputTokens,
            cacheReadInputTokens: cacheReadTokens,
            cacheCreationInputTokens: cacheWriteTokens
        )
    }

    var rates: CoachPricing.Rates {
        get { CoachPricing.Rates(input: inputPrice, output: outputPrice, cacheRead: cacheReadPrice, cacheWrite: cacheWritePrice) }
        set {
            inputPrice = newValue.input
            outputPrice = newValue.output
            cacheReadPrice = newValue.cacheRead
            cacheWritePrice = newValue.cacheWrite
        }
    }
}
