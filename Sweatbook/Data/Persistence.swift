import Foundation
import SwiftData

// MARK: - Schema

/// Version 1 of the store, frozen as it shipped. Only changed models are kept as snapshots: the
/// Coach models and the profile here, and the workout models in `SchemaV6Models.swift`,
/// `SchemaV7Models.swift` and `SchemaV8Models.swift`. The rest are shared with later versions.
enum SweatbookSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [SweatbookSchemaV4.UserProfile.self, SweatbookSchemaV1.CoachConversation.self, SweatbookSchemaV2.CoachUsageRecord.self]
            + SweatbookSchemaV6.workoutModels
    }

    @Model
    final class CoachConversation {
        var title: String
        var kindRaw: String
        var createdAt: Date
        var updatedAt: Date
        var systemPrompt: String
        var snapshotData: Data?
        var messageCount: Int = 0

        init(title: String, kindRaw: String, systemPrompt: String, createdAt: Date = .now) {
            self.title = title
            self.kindRaw = kindRaw
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.systemPrompt = systemPrompt
        }
    }
}

/// Version 2: Coach conversations can be archived (`CoachConversation.archivedAt`).
enum SweatbookSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [SweatbookSchemaV4.UserProfile.self, CoachConversation.self, SweatbookSchemaV2.CoachUsageRecord.self]
            + SweatbookSchemaV6.workoutModels
    }

    /// Usage as versions 1 and 2 stored it: tokens only, priced from the current rate card.
    @Model
    final class CoachUsageRecord {
        var date: Date
        var model: String
        var inputTokens: Int
        var outputTokens: Int
        var cacheReadTokens: Int
        var cacheWriteTokens: Int

        init(date: Date = .now, model: String, inputTokens: Int, outputTokens: Int, cacheReadTokens: Int, cacheWriteTokens: Int) {
            self.date = date
            self.model = model
            self.inputTokens = inputTokens
            self.outputTokens = outputTokens
            self.cacheReadTokens = cacheReadTokens
            self.cacheWriteTokens = cacheWriteTokens
        }
    }
}

/// Version 3: each usage record stores the prices it was billed at.
enum SweatbookSchemaV3: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(3, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [SweatbookSchemaV4.UserProfile.self, CoachConversation.self, CoachUsageRecord.self]
            + SweatbookSchemaV6.workoutModels
    }
}

/// Version 4: live-session state (stopwatch, rest length, set counts) in its own models, so the
/// models every version shares stay unchanged.
enum SweatbookSchemaV4: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(4, 0, 0) }

    static var models: [any PersistentModel.Type] {
        SweatbookSchemaV3.models + [SessionState.self, SessionSetCount.self]
    }

    /// The profile as versions 1 to 4 stored it: no body details, and the unused Bedrock region.
    @Model
    final class UserProfile {
        var name: String = ""
        var goals: String = ""
        @Attribute(.externalStorage) var photoData: Data?
        var unitRaw: String = WeightUnit.pounds.rawValue
        var defaultRestSeconds: Int = 120
        var firstWeekday: Int = 2
        var coachProviderRaw: String = CoachProvider.bedrock.rawValue
        var bedrockRegion: String = "us-east-1"
        var coachModelRaw: String = CoachModelChoice.sonnet.rawValue
        var coachEffortRaw: String = ClaudeEffort.medium.rawValue
        var coachMaxTokens: Int = CoachSettings.defaultMaxTokens

        init() {}
    }
}

/// Version 5: the profile holds age, gender, height and body weight, and drops the Bedrock region.
enum SweatbookSchemaV5: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(5, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [UserProfile.self, CoachConversation.self, CoachUsageRecord.self, SessionState.self, SessionSetCount.self]
            + SweatbookSchemaV6.workoutModels
    }
}

/// Version 6: a single day of a repeating workout can be taken off the plan (`SkippedOccurrence`).
enum SweatbookSchemaV6: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(6, 0, 0) }

    static var models: [any PersistentModel.Type] {
        SweatbookSchemaV5.models + [SkippedOccurrence.self]
    }
}

/// Version 7: an exercise in a workout can vary set by set (drop sets, pyramids, warm-ups), carry
/// a note, and be grouped with its neighbours as a superset or circuit (`WorkoutExercise`).
enum SweatbookSchemaV7: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(7, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [UserProfile.self, CoachConversation.self, CoachUsageRecord.self, SessionState.self, SessionSetCount.self,
         SkippedOccurrence.self] + workoutModels
    }
}

/// Version 8: history belongs to the exercise. Each logged set names its exercise and, when it was
/// done in a workout, that workout (`LoggedSet.exercise`, `LoggedSet.workout`), so one exercise
/// keeps one history that each screen filters. A single exercise is planned and done on its own,
/// without a workout (`ScheduledWorkout.entry`, sessions with no workout). The new relationships
/// are filled in after opening by `HistoryBackfill`.
enum SweatbookSchemaV8: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(8, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [UserProfile.self, CoachConversation.self, CoachUsageRecord.self, SessionState.self, SessionSetCount.self,
         SkippedOccurrence.self] + workoutModels
    }
}

/// Version 9: a workout keeps its place in its folder (`Workout.folderPosition`), so a folder
/// holds the order the person dragged it into. Every workout starts at 0, which keeps the
/// alphabetical order of earlier versions until the first move.
enum SweatbookSchemaV9: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(9, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            UserProfile.self, MuscleGroup.self, Exercise.self, Equipment.self, WorkoutFolder.self,
            Workout.self, WorkoutExercise.self, ScheduledWorkout.self, WorkoutSession.self, LoggedSet.self,
            CoachConversation.self, CoachUsageRecord.self, SessionState.self, SessionSetCount.self,
            SkippedOccurrence.self,
        ]
    }
}

enum SweatbookMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [
            SweatbookSchemaV1.self, SweatbookSchemaV2.self, SweatbookSchemaV3.self, SweatbookSchemaV4.self,
            SweatbookSchemaV5.self, SweatbookSchemaV6.self, SweatbookSchemaV7.self, SweatbookSchemaV8.self,
            SweatbookSchemaV9.self,
        ]
    }

    /// Every stage is lightweight: SwiftData fails a V1 store when a custom stage follows a
    /// lightweight one, so data a version needs is filled in after opening instead: prices for V2
    /// usage by `UsagePricing.storeMissingPrices`, V8 history by `HistoryBackfill.run`.
    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: SweatbookSchemaV1.self, toVersion: SweatbookSchemaV2.self),
            .lightweight(fromVersion: SweatbookSchemaV2.self, toVersion: SweatbookSchemaV3.self),
            .lightweight(fromVersion: SweatbookSchemaV3.self, toVersion: SweatbookSchemaV4.self),
            .lightweight(fromVersion: SweatbookSchemaV4.self, toVersion: SweatbookSchemaV5.self),
            .lightweight(fromVersion: SweatbookSchemaV5.self, toVersion: SweatbookSchemaV6.self),
            .lightweight(fromVersion: SweatbookSchemaV6.self, toVersion: SweatbookSchemaV7.self),
            .lightweight(fromVersion: SweatbookSchemaV7.self, toVersion: SweatbookSchemaV8.self),
            .lightweight(fromVersion: SweatbookSchemaV8.self, toVersion: SweatbookSchemaV9.self),
        ]
    }
}

// MARK: - Container

enum Persistence {
    /// Named store, so it never collides with the template's default store from early builds.
    private nonisolated static let storeName = "Sweatbook"

    private nonisolated static var schema: Schema { Schema(versionedSchema: SweatbookSchemaV9.self) }

    /// The app's store on disk, seeded with the built-in library and a profile.
    /// Runs off the main actor: migrating and backfilling an old store can take long enough to
    /// freeze the launch animation.
    @concurrent static func makeContainer() async throws -> ModelContainer {
        try makeContainer(configuration: ModelConfiguration(storeName, schema: schema))
    }

    /// The store at `url`, migrated to the current version and seeded, as the app opens its own.
    static func makeContainer(at url: URL) throws -> ModelContainer {
        try makeContainer(configuration: ModelConfiguration(schema: schema, url: url))
    }

    private nonisolated static func makeContainer(configuration: ModelConfiguration) throws -> ModelContainer {
        let container = try ModelContainer(for: schema, migrationPlan: SweatbookMigrationPlan.self, configurations: configuration)
        let context = ModelContext(container)
        try Seeder.seed(context)
        try UsagePricing.storeMissingPrices(context)
        try HistoryBackfill.run(context)
        return container
    }

    /// An empty, seeded store in memory, for tests and previews.
    static func makeInMemoryContainer() throws -> ModelContainer {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: configuration)
        try Seeder.seed(container.mainContext)
        return container
    }
}

// MARK: - Usage prices

nonisolated enum UsagePricing {
    /// Gives usage recorded before prices were stored the rates it was shown at, freezing its
    /// cost. Every rate card has a non-zero input price, so a zero one means "not yet stored";
    /// once filled, a record is never repriced. Safe to run on every launch.
    static func storeMissingPrices(_ context: ModelContext) throws {
        let unpriced = try context.fetch(FetchDescriptor<CoachUsageRecord>(predicate: #Predicate { $0.inputPrice == 0 }))
        guard !unpriced.isEmpty else { return }
        for record in unpriced {
            record.rates = CoachPricing.rates(for: record.model, usage: record.usage)
        }
        try context.save()
    }
}

// MARK: - Seeding

nonisolated enum Seeder {
    /// Inserts any built-in muscle groups and exercises not yet in the store, and the profile row.
    /// Safe to run on every launch.
    static func seed(_ context: ModelContext) throws {
        let existingGroups = try context.fetch(FetchDescriptor<MuscleGroup>())
        var groupsByKey = Dictionary(existingGroups.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        for (order, seed) in LibrarySeed.groups.enumerated() where groupsByKey[seed.key] == nil {
            let group = MuscleGroup(key: seed.key, name: seed.name, region: seed.region, sortOrder: order)
            context.insert(group)
            groupsByKey[seed.key] = group
        }

        let existingKeys = Set(try context.fetch(FetchDescriptor<Exercise>()).map(\.key))
        for seed in LibrarySeed.exercises where !existingKeys.contains(seed.key) {
            context.insert(Exercise(
                key: seed.key,
                name: seed.name,
                muscleGroup: groupsByKey[seed.group],
                equipmentKind: seed.equipment,
                tracking: seed.tracking,
                isCustom: false
            ))
        }

        if try context.fetchCount(FetchDescriptor<UserProfile>()) == 0 {
            context.insert(UserProfile())
        }
        try context.save()
    }
}
