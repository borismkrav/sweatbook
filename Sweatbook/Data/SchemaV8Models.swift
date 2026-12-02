import Foundation
import SwiftData

/// The workout and history models exactly as version 8 stored them, before a workout kept its
/// place in its folder in version 9 (`Workout.folderPosition`).
///
/// The same rules as `SchemaV6Models.swift` apply: SwiftData recognises a store by comparing its
/// models with each version's, so these copies keep every stored property, type, default,
/// relationship and constraint of that time, and are frozen together because relationships tie
/// them to each other. Never change them; `Version8StoreTests` writes a store with them and opens
/// it the way the app does to prove they still match.
extension SweatbookSchemaV8 {
    @Model
    final class MuscleGroup {
        #Unique<MuscleGroup>([\.key])

        var key: String
        var name: String
        var regionRaw: String
        var sortOrder: Int

        @Relationship(inverse: \Exercise.muscleGroup) var exercises: [Exercise] = []

        init(key: String, name: String, regionRaw: String, sortOrder: Int) {
            self.key = key
            self.name = name
            self.regionRaw = regionRaw
            self.sortOrder = sortOrder
        }
    }

    @Model
    final class Exercise {
        #Unique<Exercise>([\.key])

        var key: String
        var name: String
        var muscleGroup: MuscleGroup?
        var equipmentKindRaw: String
        var equipment: Equipment?
        var trackingRaw: String
        var defaultRestSeconds: Int?
        var isCustom: Bool
        var isArchived: Bool = false
        var createdAt: Date

        @Relationship(inverse: \WorkoutExercise.exercise) var workoutEntries: [WorkoutExercise] = []
        @Relationship(deleteRule: .nullify, inverse: \LoggedSet.exercise) var loggedSets: [LoggedSet] = []

        init(key: String, name: String, equipmentKindRaw: String, trackingRaw: String, isCustom: Bool, createdAt: Date) {
            self.key = key
            self.name = name
            self.equipmentKindRaw = equipmentKindRaw
            self.trackingRaw = trackingRaw
            self.isCustom = isCustom
            self.createdAt = createdAt
        }
    }

    @Model
    final class Equipment {
        var name: String
        var categoryRaw: String
        var isAvailable: Bool = true
        var createdAt: Date

        @Relationship(deleteRule: .nullify, inverse: \Exercise.equipment) var exercises: [Exercise] = []

        init(name: String, categoryRaw: String, createdAt: Date) {
            self.name = name
            self.categoryRaw = categoryRaw
            self.createdAt = createdAt
        }
    }

    @Model
    final class WorkoutFolder {
        var name: String
        var createdAt: Date

        @Relationship(deleteRule: .nullify, inverse: \Workout.folder) var workouts: [Workout] = []

        init(name: String, createdAt: Date) {
            self.name = name
            self.createdAt = createdAt
        }
    }

    @Model
    final class Workout {
        var name: String
        var typeRaw: String
        var folder: WorkoutFolder?
        var repeatWeekdays: [Int] = []
        var isSaved: Bool
        var isArchived: Bool = false
        var createdAt: Date

        @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.workout) var entries: [WorkoutExercise] = []
        @Relationship(deleteRule: .cascade, inverse: \ScheduledWorkout.workout) var scheduledDates: [ScheduledWorkout] = []
        @Relationship(deleteRule: .cascade, inverse: \WorkoutSession.workout) var sessions: [WorkoutSession] = []
        @Relationship(deleteRule: .nullify, inverse: \LoggedSet.workout) var loggedSets: [LoggedSet] = []

        init(name: String, typeRaw: String, isSaved: Bool, createdAt: Date) {
            self.name = name
            self.typeRaw = typeRaw
            self.isSaved = isSaved
            self.createdAt = createdAt
        }
    }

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
        var isRemoved: Bool = false
        var sessionOnly: WorkoutSession?
        var plannedOn: ScheduledWorkout?
        var setTargetsData: Data?
        var groupKey: String?
        var note: String = ""

        @Relationship(deleteRule: .cascade, inverse: \LoggedSet.entry) var loggedSets: [LoggedSet] = []

        init(position: Int, targetSets: Int) {
            self.position = position
            self.targetSets = targetSets
        }
    }

    @Model
    final class ScheduledWorkout {
        var workout: Workout?
        @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.plannedOn) var entry: WorkoutExercise?
        var date: Date
        var createdAt: Date

        init(date: Date, createdAt: Date) {
            self.date = date
            self.createdAt = createdAt
        }
    }

    @Model
    final class WorkoutSession {
        var workout: Workout?
        var startedAt: Date
        var endedAt: Date?
        var currentPosition: Int = 0
        var restEndsAt: Date?

        @Relationship(deleteRule: .cascade, inverse: \LoggedSet.session) var sets: [LoggedSet] = []
        @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.sessionOnly) var sessionOnlyEntries: [WorkoutExercise] = []

        init(startedAt: Date) {
            self.startedAt = startedAt
        }
    }

    @Model
    final class LoggedSet {
        var session: WorkoutSession?
        var entry: WorkoutExercise?
        var exercise: Exercise?
        var workout: Workout?
        var index: Int
        var weightKilograms: Double?
        var reps: Int?
        var seconds: Int?
        var meters: Double?
        var loggedAt: Date

        init(index: Int, loggedAt: Date) {
            self.index = index
            self.loggedAt = loggedAt
        }
    }

    /// Every frozen model, for the version 8 schema.
    static var workoutModels: [any PersistentModel.Type] {
        [
            MuscleGroup.self, Exercise.self, Equipment.self, WorkoutFolder.self, Workout.self,
            WorkoutExercise.self, ScheduledWorkout.self, WorkoutSession.self, LoggedSet.self,
        ]
    }
}
