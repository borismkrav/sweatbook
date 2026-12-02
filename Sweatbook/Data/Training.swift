import Foundation
import SwiftData

// MARK: - Set values

/// One set's numbers, detached from storage, for comparisons and display.
nonisolated struct SetValue: Hashable, Sendable {
    var weightKilograms: Double?
    var reps: Int?
    var seconds: Int?
    var meters: Double?

    func formatted(_ tracking: TrackingType, unit: WeightUnit) -> String {
        Format.setValue(
            tracking: tracking, weightKilograms: weightKilograms, reps: reps, seconds: seconds, meters: meters, unit: unit
        )
    }

    /// DESIGN.md §12 for weight × reps; for other tracking, the bigger number wins.
    func trend(against last: SetValue, tracking: TrackingType) -> SBTrend {
        switch tracking {
        case .weightReps:
            SBTrend(weight: weightKilograms ?? 0, reps: reps ?? 0, lastWeight: last.weightKilograms ?? 0, lastReps: last.reps ?? 0)
        case .repsOnly:
            Self.compare(Double(reps ?? 0), Double(last.reps ?? 0))
        case .time:
            Self.compare(Double(seconds ?? 0), Double(last.seconds ?? 0))
        case .distance:
            Self.compare(meters ?? 0, last.meters ?? 0)
        }
    }

    private static func compare(_ value: Double, _ last: Double) -> SBTrend {
        value == last ? .same : (value > last ? .more : .less)
    }
}

extension LoggedSet {
    var value: SetValue { SetValue(weightKilograms: weightKilograms, reps: reps, seconds: seconds, meters: meters) }
}

// MARK: - History

/// What was logged for one exercise the last time it was done where it's being looked at.
struct LastPerformance {
    let date: Date
    let sets: [SetValue]
}

enum History {
    /// An exercise's history as seen from `entry`: in a workout, only that workout's sessions, so
    /// the same exercise in another workout never sets its numbers; for a single exercise, every
    /// session it was ever done in.
    static func sets(for entry: WorkoutExercise) -> [LoggedSet] {
        guard let exercise = entry.exercise else { return [] }
        guard let workout = entry.workout else { return exercise.loggedSets }
        let workoutID = workout.persistentModelID
        return exercise.loggedSets.filter { $0.workout?.persistentModelID == workoutID }
    }

    /// The sets logged for `entry` in its most recent finished session, skipping `current`, from
    /// its history as `sets(for:)` filters it.
    static func lastPerformance(for entry: WorkoutExercise, excluding current: WorkoutSession? = nil) -> LastPerformance? {
        let finished = sets(for: entry).filter { set in
            guard let session = set.session, session.isFinished else { return false }
            return session.persistentModelID != current?.persistentModelID
        }
        guard let latest = finished.compactMap(\.session).max(by: { $0.startedAt < $1.startedAt }) else { return nil }
        let sets = finished
            .filter { $0.session?.persistentModelID == latest.persistentModelID }
            .sorted { $0.index < $1.index }
            .map(\.value)
        return LastPerformance(date: latest.startedAt, sets: sets)
    }

    /// "Today", "Yesterday", "7 days ago".
    static func daysAgo(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        switch days {
        case ..<1: return String(localized: "Today")
        case 1: return String(localized: "Yesterday")
        default:
            let span = Duration.seconds(days * 86_400).formatted(.units(allowed: [.days], width: .wide))
            return String(localized: "\(span) ago")
        }
    }
}

// MARK: - Targets and summaries

extension WorkoutExercise {
    /// The first set's target as a set value, for a single effort's target and starting numbers.
    var targetValue: SetValue { setTarget(at: 0).value }

    /// "3 × 10 @ 135 lb", "4 × 12–6 @ 60–80 kg", "3 × 00:45", "3.1 mi".
    func targetLabel(unit: WeightUnit) -> String {
        SetPlan.label(setTargets, tracking: tracking, unit: unit)
    }

    /// Sets × reps without weight: "3 × 10", or "4×6" when `spaced` is false for dense rows.
    func scheme(unit: WeightUnit, spaced: Bool = true) -> String {
        SetPlan.scheme(setTargets, tracking: tracking, unit: unit, spaced: spaced)
    }

    func restSeconds(defaultRest: Int) -> Int {
        restSeconds ?? exercise?.defaultRestSeconds ?? defaultRest
    }

    /// Rough time for the exercise: work plus rest between sets.
    func estimatedSeconds(defaultRest: Int) -> Int {
        SetPlan.estimatedSeconds(setTargets, tracking: tracking, rest: restSeconds(defaultRest: defaultRest))
    }
}

extension Exercise {
    /// The workout type of this exercise done on its own, from its seeded muscle group.
    var workoutType: WorkoutType {
        switch muscleGroup?.key {
        case "cardio": .cardio
        case "mobility": .mobility
        default: .strength
        }
    }
}

extension Workout {
    /// "6 exercises"
    var exerciseCountLabel: String { Summary.exerciseCount(templateEntries.count) }

    /// The subtext under a workout's name on every screen that lists one (`Summary.text`).
    func summary(session: WorkoutSession? = nil) -> String {
        Summary.text(type: type, exerciseCount: templateEntries.count, session: session)
    }

    /// The folder's name for lists that mix every folder; nil for No folder (`Summary.folderName`).
    var folderName: String? { Summary.folderName(folder) }
}

/// The subtext under a workout's or single exercise's name on every screen that lists one, so
/// Home, Plan and Workouts always agree.
enum Summary {
    /// Rows have no eyebrow, so the type leads. A workout shows its exercise count ("Strength · 6
    /// exercises"). A single exercise drops the count, since "1 exercise" says nothing, and adds
    /// what was done only once `session` is finished: the time for cardio ("Cardio · 32:15"), the
    /// sets logged otherwise ("Strength · 3 sets").
    static func text(type: WorkoutType, exerciseCount: Int, session: WorkoutSession?) -> String {
        guard exerciseCount == 1 else { return "\(type.label) · \(Self.exerciseCount(exerciseCount))" }
        guard let session, session.isFinished, let done = doneLabel(of: session, type: type) else { return type.label }
        return "\(type.label) · \(done)"
    }

    /// "Strength · 6 exercises · Gym days". Plan and its workout picker list workouts from every
    /// folder together, where two folders can hold workouts with the same name, so the folder comes
    /// last to keep the type leading as on every other screen.
    static func withFolder(_ summary: String, folder: WorkoutFolder?) -> String {
        guard let name = folderName(folder) else { return summary }
        return "\(summary) · \(name)"
    }

    /// The folder's name, or nil for No folder, which adds nothing to a list.
    static func folderName(_ folder: WorkoutFolder?) -> String? {
        guard let name = folder?.name, !name.isEmpty else { return nil }
        return name
    }

    /// "6 exercises"
    static func exerciseCount(_ count: Int) -> String {
        count == 1 ? String(localized: "1 exercise") : String(localized: "\(count) exercises")
    }

    private static func doneLabel(of session: WorkoutSession, type: WorkoutType) -> String? {
        if type == .cardio {
            let seconds = SessionProgress.effort(in: session).seconds ?? 0
            return seconds > 0 ? Format.stopwatch(seconds: seconds) : nil
        }
        let sets = session.sets.count
        return sets > 0 ? String(AttributedString(localized: "^[\(sets) set](inflect: true)").characters) : nil
    }
}

extension Workout {
    /// "Mondays · Thursdays", or nil when the workout doesn't repeat.
    func repeatLabel(calendar: Calendar = .current) -> String? {
        guard !repeatWeekdays.isEmpty else { return nil }
        let names = calendar.standaloneWeekdaySymbols
        return repeatWeekdays.sorted { Weekdays.order($0, calendar: calendar) < Weekdays.order($1, calendar: calendar) }
            .map { String(localized: "\(names[$0 - 1])s") }
            .joined(separator: " · ")
    }
}

/// Weekday helpers that respect the person's first day of the week.
enum Weekdays {
    /// `Calendar` weekday numbers in display order, starting from `calendar.firstWeekday`.
    static func ordered(calendar: Calendar) -> [Int] {
        (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
    }

    static func order(_ weekday: Int, calendar: Calendar) -> Int {
        (weekday - calendar.firstWeekday + 7) % 7
    }
}

// MARK: - Sessions

/// What a session does and a plan row shows: a workout, or a single exercise on its own with its
/// targets (its plan entry while planned, its session's entry once started).
enum SessionSubject {
    case workout(Workout)
    case exercise(WorkoutExercise)

    var id: PersistentIdentifier {
        switch self {
        case .workout(let workout): workout.persistentModelID
        case .exercise(let entry): entry.persistentModelID
        }
    }

    var workout: Workout? {
        if case .workout(let workout) = self { workout } else { nil }
    }

    var name: String {
        switch self {
        case .workout(let workout): workout.name
        case .exercise(let entry): entry.name
        }
    }

    var type: WorkoutType {
        switch self {
        case .workout(let workout): workout.type
        case .exercise(let entry): entry.exercise?.workoutType ?? .strength
        }
    }

    /// The exercises it's made of, in order.
    var entries: [WorkoutExercise] {
        switch self {
        case .workout(let workout): workout.templateEntries
        case .exercise(let entry): [entry]
        }
    }
}

extension WorkoutSession {
    /// The exercise of a session that isn't a workout: the single exercise it was started for.
    var singleEntry: WorkoutExercise? {
        workout == nil ? sessionOnlyEntries.min { $0.position < $1.position } : nil
    }

    /// The workout's name, or the single exercise's.
    var name: String { workout?.name ?? singleEntry?.name ?? "" }

    var type: WorkoutType { workout?.type ?? singleEntry?.exercise?.workoutType ?? .strength }

    /// Whether this session is `subject` being done: the same workout, or the same exercise on its own.
    func isDoing(_ subject: SessionSubject) -> Bool {
        switch subject {
        case .workout(let workout):
            return self.workout?.persistentModelID == workout.persistentModelID
        case .exercise(let entry):
            guard let exercise = entry.exercise, let mine = singleEntry?.exercise else { return false }
            return mine.persistentModelID == exercise.persistentModelID
        }
    }
}

// MARK: - Plan

/// One workout, or one single exercise, on one day of the plan.
struct PlanItem: Identifiable {
    enum State: Hashable {
        /// Finished on this day.
        case done
        /// Planned for today and not finished yet.
        case today
        /// Planned for a later day.
        case planned
        /// Planned for an earlier day and never done.
        case skipped
    }

    let subject: SessionSubject
    let state: State
    /// The finished session, for done items.
    let session: WorkoutSession?

    var id: String { "\(subject.id.hashValue)-\(session?.persistentModelID.hashValue ?? 0)-\(state)" }

    var name: String { subject.name }
    var type: WorkoutType { subject.type }

    /// "Strength · 6 exercises", or for a single exercise "Cardio", then "Cardio · 32:15" once done.
    var summary: String { Summary.text(type: type, exerciseCount: subject.entries.count, session: session) }

    /// The summary with the workout's folder, for Plan (`Summary.withFolder`). A single exercise has none.
    var summaryWithFolder: String { Summary.withFolder(summary, folder: subject.workout?.folder) }

    /// A done session is history; anything not done can be taken off the plan.
    var canBeRemoved: Bool { state != .done }
}

enum Planner {
    /// Everything on the plan for `date`: what was done that day, then what is planned and not yet done.
    static func items(
        on date: Date,
        workouts: [Workout],
        scheduled: [ScheduledWorkout],
        sessions: [WorkoutSession],
        skipped: [SkippedOccurrence] = [],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [PlanItem] {
        let day = calendar.startOfDay(for: date)
        let today = calendar.startOfDay(for: now)

        let done = sessions
            .filter { $0.isFinished && calendar.isDate($0.startedAt, inSameDayAs: day) }
            .sorted { $0.startedAt < $1.startedAt }
            .compactMap { session -> PlanItem? in
                let subject = session.workout.map(SessionSubject.workout) ?? session.singleEntry.map(SessionSubject.exercise)
                return subject.map { PlanItem(subject: $0, state: .done, session: session) }
            }
        var doneWorkouts = Set(done.compactMap { $0.subject.workout?.persistentModelID })
        // Each single exercise done that day stands for one of the same exercise planned that day.
        var doneExercises: [PersistentIdentifier: Int] = [:]
        for item in done {
            if case .exercise(let entry) = item.subject, let id = entry.exercise?.persistentModelID {
                doneExercises[id, default: 0] += 1
            }
        }

        // Keys are only encoded on a day that has skips, which is rare.
        let skippedKeys = Set(skipped.filter { calendar.isDate($0.date, inSameDayAs: day) }.map(\.workoutKey))
        let repeating = workouts
            .filter { workout in
                repeats(workout, on: day, calendar: calendar)
                    && (skippedKeys.isEmpty || !skippedKeys.contains(StoredIdentifier.key(workout.persistentModelID)))
            }
            .map(SessionSubject.workout)
        let oneOff = scheduled
            .filter { calendar.isDate($0.date, inSameDayAs: day) }
            .compactMap { row -> SessionSubject? in
                if let workout = row.workout { return workout.isArchived ? nil : .workout(workout) }
                return row.entry.map(SessionSubject.exercise)
            }

        let planned = (repeating + oneOff).filter { subject in
            switch subject {
            case .workout(let workout):
                return doneWorkouts.insert(workout.persistentModelID).inserted
            case .exercise(let entry):
                guard let id = entry.exercise?.persistentModelID, let count = doneExercises[id], count > 0 else { return true }
                doneExercises[id] = count - 1
                return false
            }
        }
        let state: PlanItem.State = day < today ? .skipped : (day == today ? .today : .planned)
        return done + planned.map { PlanItem(subject: $0, state: state, session: nil) }
    }

    // MARK: Single exercises

    /// Plans one exercise on `day` on its own, such as a run: a plan row that holds its targets,
    /// with no workout. Returns the entry with those targets.
    @discardableResult
    static func plan(_ exercise: Exercise, on day: Date, in context: ModelContext,
                     calendar: Calendar = .current) -> WorkoutExercise {
        let entry = WorkoutExercise.defaults(for: exercise, position: 0)
        // A timed cardio piece is one continuous effort, not short intervals.
        if exercise.workoutType == .cardio, exercise.tracking == .time {
            entry.targetSets = 1
            entry.targetSeconds = singleCardioSeconds
        }
        context.insert(entry)
        context.insert(ScheduledWorkout(entry: entry, date: calendar.startOfDay(for: day)))
        context.saveReportingFailure()
        return entry
    }

    static let singleCardioSeconds = 30 * 60

    /// Takes a single exercise off the plan, with its targets. Sessions it was done in are separate
    /// and stay in history.
    static func unplan(_ entry: WorkoutExercise, in context: ModelContext) {
        if let row = entry.plannedOn { context.delete(row) }
        context.saveReportingFailure()
    }

    /// Takes `workout` off `day`. An unsaved one-off that is then on no other day and was never
    /// done is deleted, since nothing else shows it.
    static func unplan(_ workout: Workout, on day: Date, in context: ModelContext, calendar: Calendar = .current) {
        for entry in workout.scheduledDates where calendar.isDate(entry.date, inSameDayAs: day) {
            context.delete(entry)
        }
        let remaining = workout.scheduledDates.filter { !calendar.isDate($0.date, inSameDayAs: day) }
        if !workout.isSaved, workout.sessions.isEmpty, remaining.isEmpty {
            context.delete(workout)
        }
        context.saveReportingFailure()
    }

    /// Whether `workout`'s weekly repeat puts it on `day`, before any skip.
    static func repeats(_ workout: Workout, on day: Date, calendar: Calendar = .current) -> Bool {
        workout.isSaved && !workout.isArchived && workout.repeatWeekdays.contains(calendar.component(.weekday, from: day))
            && calendar.startOfDay(for: workout.createdAt) <= calendar.startOfDay(for: day)
    }

    // MARK: Removing sessions

    /// Whether `workout` is on the plan after `day` too, so removing it can mean "this one" or
    /// "this and every later one".
    static func hasLaterSessions(of workout: Workout, after day: Date, calendar: Calendar = .current) -> Bool {
        let day = calendar.startOfDay(for: day)
        return !workout.repeatWeekdays.isEmpty || workout.scheduledDates.contains { calendar.startOfDay(for: $0.date) > day }
    }

    /// Takes the session on `day` off the plan: a repeat skips that day only, a one-off date goes.
    static func removeSession(of workout: Workout, on day: Date, in context: ModelContext, calendar: Calendar = .current) {
        let day = calendar.startOfDay(for: day)
        if repeats(workout, on: day, calendar: calendar) {
            context.insert(SkippedOccurrence(workoutID: workout.persistentModelID, date: day))
        }
        unplan(workout, on: day, in: context, calendar: calendar)
    }

    /// Takes the session on `day` and every later one off the plan. The workout stops repeating,
    /// so its repeats from today until `day` become one-off dates to stay planned. The workout
    /// itself stays in saved workouts.
    static func removeSessions(
        of workout: Workout, from day: Date, now: Date = .now, in context: ModelContext, calendar: Calendar = .current
    ) {
        let day = calendar.startOfDay(for: day)
        let key = StoredIdentifier.key(workout.persistentModelID)
        let skips = (try? context.fetch(FetchDescriptor<SkippedOccurrence>(predicate: #Predicate { $0.workoutKey == key }))) ?? []
        let skippedDates = Set(skips.map { calendar.startOfDay(for: $0.date) })
        let plannedDates = Set(workout.scheduledDates.map { calendar.startOfDay(for: $0.date) })

        var date = calendar.startOfDay(for: now)
        while date < day {
            if repeats(workout, on: date, calendar: calendar), !skippedDates.contains(date), !plannedDates.contains(date) {
                context.insert(ScheduledWorkout(workout: workout, date: date))
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: date) else { break }
            date = next
        }
        workout.repeatWeekdays = []
        skips.forEach(context.delete)

        let later = workout.scheduledDates.filter { calendar.startOfDay(for: $0.date) >= day }
        later.forEach(context.delete)
        let remaining = workout.scheduledDates.filter { calendar.startOfDay(for: $0.date) < day }
        if !workout.isSaved, workout.sessions.isEmpty, remaining.isEmpty {
            context.delete(workout)
        }
        context.saveReportingFailure()
    }

    /// How many weeks `date` is from the week containing `now` (negative for earlier weeks),
    /// counted between week starts so the time of day never shifts the answer.
    static func weekOffset(of date: Date, from now: Date = .now, calendar: Calendar = .current) -> Int {
        guard let current = calendar.dateInterval(of: .weekOfYear, for: now)?.start,
              let target = calendar.dateInterval(of: .weekOfYear, for: date)?.start else { return 0 }
        return calendar.dateComponents([.weekOfYear], from: current, to: target).weekOfYear ?? 0
    }
}

// MARK: - Stats

enum Stats {
    /// Total weight × reps lifted in finished sessions per week, oldest first, for `weeks` weeks
    /// ending with the week that contains `now`.
    static func weeklyVolume(
        sessions: [WorkoutSession], weeks: Int, now: Date = .now, calendar: Calendar = .current
    ) -> [(start: Date, kilograms: Double)] {
        guard let thisWeek = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return [] }
        return (0..<weeks).reversed().compactMap { offset in
            guard let start = calendar.date(byAdding: .weekOfYear, value: -offset, to: thisWeek),
                  let end = calendar.date(byAdding: .weekOfYear, value: 1, to: start) else { return nil }
            let total = sessions
                .filter { $0.isFinished && $0.startedAt >= start && $0.startedAt < end }
                .flatMap(\.sets)
                .reduce(0) { $0 + $1.volumeKilograms }
            return (start, total)
        }
    }
}
