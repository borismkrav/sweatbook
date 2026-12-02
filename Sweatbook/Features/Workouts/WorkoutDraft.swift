import Foundation
import SwiftData

/// Build workout's editable copy of a workout. The screen edits this and writes it back on
/// Save, so Cancel never leaves half-made changes behind.
struct WorkoutDraft: Equatable {
    struct Entry: Equatable, Identifiable {
        let id: UUID
        /// The stored entry this edits; nil for one added in this edit.
        var entryID: PersistentIdentifier?
        var exerciseID: PersistentIdentifier
        /// One target per set, in order; never empty.
        var sets: [SetTarget]
        var restSeconds: Int?
        var note = ""
        /// Shared with its neighbours for a superset or circuit (`ExerciseGroups`).
        var groupKey: String?
    }

    var name = ""
    var type: WorkoutType = .strength
    var entries: [Entry] = []
    var repeatWeekdays: Set<Int> = []
    /// One-off planned days (start of day), today or later.
    var dates: Set<Date> = []
    /// The day picked with Choose date (or the planner day the form opened from). Kept apart
    /// from `dates` because it gates Plan it; saving plans it like any other date.
    var chosenDate: Date?

    init() {}

    init(_ workout: Workout, today: Date = .now, calendar: Calendar = .current) {
        name = workout.name
        type = workout.type
        entries = workout.templateEntries.compactMap { entry in
            guard let exercise = entry.exercise else { return nil }
            return Entry(
                id: UUID(), entryID: entry.persistentModelID, exerciseID: exercise.persistentModelID,
                sets: entry.setTargets, restSeconds: entry.restSeconds, note: entry.note, groupKey: entry.groupKey
            )
        }
        repeatWeekdays = Set(workout.repeatWeekdays)
        let start = calendar.startOfDay(for: today)
        dates = Set(workout.scheduledDates.map(\.date).filter { $0 >= start })
    }

    static func entry(for exercise: Exercise) -> Entry {
        Entry(id: UUID(), entryID: nil, exerciseID: exercise.persistentModelID,
              sets: WorkoutExercise.defaults(for: exercise, position: 0).setTargets)
    }

    /// The draft's copy of a stored or proposed entry, as a new entry of this draft.
    static func entry(copying entry: WorkoutExercise) -> Entry? {
        guard let exercise = entry.exercise else { return nil }
        return Entry(id: UUID(), entryID: nil, exerciseID: exercise.persistentModelID, sets: entry.setTargets,
                     restSeconds: entry.restSeconds, note: entry.note, groupKey: entry.groupKey)
    }

    // MARK: Supersets, circuits and order

    /// What linking the entries at `index` and `index + 1` would do.
    enum LinkChoice: Equatable {
        /// Both stand alone: they become a superset.
        case superset
        /// One is in a group and the other stands alone: it joins, making a circuit.
        case extendGroup
        /// Each is in a different group, so the intent is unclear: pair just these two, or join
        /// both groups into one circuit. The screen asks.
        case ambiguous
    }

    /// How two entries are joined into a group: a fresh pair, or everything linked to either.
    enum LinkKind {
        case superset, circuit
    }

    private var keys: [String?] { entries.map(\.groupKey) }

    /// The group (superset or circuit) the entry at `index` is in.
    func group(containing index: Int) -> Range<Int>? {
        ExerciseGroups.run(containing: index, in: keys)
    }

    /// Whether the entries at `index` and `index + 1` are in the same group.
    func isLinkedWithNext(_ index: Int) -> Bool {
        group(containing: index)?.contains(index + 1) ?? false
    }

    /// What linking the entries at `index` and `index + 1` means; nil when they can't be linked.
    func linkChoice(_ index: Int) -> LinkChoice? {
        guard entries.indices.contains(index + 1), !isLinkedWithNext(index) else { return nil }
        switch (group(containing: index), group(containing: index + 1)) {
        case (nil, nil): return .superset
        case (_?, _?): return .ambiguous
        default: return .extendGroup
        }
    }

    /// Links the entries at `index` and `index + 1`. A superset takes each out of any group it was
    /// in (a pair left behind with one exercise ends); a circuit joins both groups into one.
    mutating func link(_ index: Int, as kind: LinkKind) {
        guard linkChoice(index) != nil else { return }
        let key = UUID().uuidString
        switch kind {
        case .superset:
            entries[index].groupKey = key
            entries[index + 1].groupKey = key
        case .circuit:
            let joined = [group(containing: index), group(containing: index + 1)].compactMap(\.self)
            for position in joined.flatMap(Array.init) + [index, index + 1] { entries[position].groupKey = key }
        }
        normalizeGroups()
    }

    /// Splits the group between `index` and `index + 1`; a side left with one exercise stands alone.
    mutating func unlinkWithNext(_ index: Int) {
        guard isLinkedWithNext(index), let run = group(containing: index) else { return }
        let key = UUID().uuidString
        for position in (index + 1)..<run.upperBound { entries[position].groupKey = key }
        normalizeGroups()
    }

    /// Takes the entry at `index` out of its group; out of the middle of a circuit splits it in two.
    mutating func unlink(_ index: Int) {
        guard let run = group(containing: index) else { return }
        if index > run.lowerBound, index < run.upperBound - 1 {
            let key = UUID().uuidString
            for position in (index + 1)..<run.upperBound { entries[position].groupKey = key }
        }
        entries[index].groupKey = nil
        normalizeGroups()
    }

    /// Moves the entries with `ids` to just before `destination` (nil = the end), keeping their
    /// order. A group keeps the exercises still side by side, in any order; one dropped into its
    /// middle splits it, and a side left with one exercise stands alone.
    mutating func move(_ ids: [Entry.ID], before destination: Entry.ID?) {
        let moving = entries.filter { ids.contains($0.id) }
        guard !moving.isEmpty else { return }
        var remaining = entries.filter { !ids.contains($0.id) }
        let insertion = destination.flatMap { id in remaining.firstIndex { $0.id == id } } ?? remaining.endIndex
        remaining.insert(contentsOf: moving, at: insertion)
        entries = remaining
        normalizeGroups()
    }

    /// Keeps groups to neighbours the person can see together, after moves and removals too.
    mutating func normalizeGroups() {
        let keys = ExerciseGroups.normalized(entries.map(\.groupKey))
        for index in entries.indices where entries[index].groupKey != keys[index] {
            entries[index].groupKey = keys[index]
        }
    }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// A workout needs a name and at least one exercise before it can be saved.
    var isComplete: Bool { !trimmedName.isEmpty && !entries.isEmpty }

    /// Plan it saves the workout onto the chosen day, so it needs both.
    var canPlan: Bool { isComplete && chosenDate != nil }

    // MARK: Saving

    /// Writes the draft into `workout` (or a new workout), keeping removed entries for history.
    @discardableResult
    func save(into workout: Workout?, context: ModelContext, today: Date = .now, calendar: Calendar = .current) -> Workout {
        let target = workout ?? Workout(name: trimmedName, type: type)
        if workout == nil { context.insert(target) }
        target.name = trimmedName
        target.type = type
        target.isSaved = true
        target.repeatWeekdays = repeatWeekdays.sorted()

        let keptIDs = Set(entries.compactMap(\.entryID))
        let groupKeys = ExerciseGroups.normalized(entries.map(\.groupKey))
        for stored in target.templateEntries where !keptIDs.contains(stored.persistentModelID) {
            stored.isRemoved = true
        }
        for (position, draft) in entries.enumerated() {
            guard let exercise = context.model(for: draft.exerciseID) as? Exercise else { continue }
            let stored = draft.entryID.flatMap { context.model(for: $0) as? WorkoutExercise }
                ?? SessionActions.add(exercise, to: target, in: context)
            stored.position = position
            draft.apply(to: stored)
            stored.groupKey = groupKeys[position]
        }

        var planned = dates
        if let chosenDate { planned.insert(calendar.startOfDay(for: chosenDate)) }
        let start = calendar.startOfDay(for: today)
        for scheduled in target.scheduledDates where scheduled.date >= start && !planned.contains(scheduled.date) {
            context.delete(scheduled)
        }
        let existing = Set(target.scheduledDates.map(\.date))
        for date in planned where !existing.contains(date) {
            context.insert(ScheduledWorkout(workout: target, date: date))
        }
        context.saveReportingFailure()
        return target
    }
}

extension WorkoutDraft.Entry {
    /// The draft of a stored entry, to edit its targets in place (`apply(to:)` writes them back).
    static func editing(_ stored: WorkoutExercise) -> Self? {
        guard var entry = WorkoutDraft.entry(copying: stored) else { return nil }
        entry.entryID = stored.persistentModelID
        return entry
    }

    /// Writes this entry's sets, rest and note into `stored`.
    func apply(to stored: WorkoutExercise) {
        stored.setTargets = sets
        stored.restSeconds = restSeconds
        stored.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
