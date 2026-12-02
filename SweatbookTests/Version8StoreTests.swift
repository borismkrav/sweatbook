import Foundation
import SwiftData
import Testing
@testable import Sweatbook

/// A store written at schema version 8 opens as version 9 the way the app opens its own, with
/// every folder still in alphabetical order until the person moves something. The store is
/// written with the frozen models in `SchemaV8Models.swift`, so this also fails if they drift
/// from what version 8 stored.
@MainActor
struct Version8StoreTests {
    private typealias V8 = SweatbookSchemaV8

    /// Writes a version 8 store: a "Gym days" folder with two workouts, one in No folder, and a
    /// set logged in one of them.
    private func writeVersion8Store() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "Sweatbook.store")
        let schema = Schema(versionedSchema: SweatbookSchemaV8.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
        let context = container.mainContext

        let gym = V8.WorkoutFolder(name: "Gym days", createdAt: .now)
        context.insert(gym)
        let squat = V8.Exercise(key: "back-squat", name: "Back Squat", equipmentKindRaw: EquipmentKind.barbell.rawValue,
                                trackingRaw: TrackingType.weightReps.rawValue, isCustom: false, createdAt: .now)
        context.insert(squat)
        for name in ["Upper push", "Lower body"] {
            let workout = V8.Workout(name: name, typeRaw: WorkoutType.strength.rawValue, isSaved: true, createdAt: .now)
            context.insert(workout)
            workout.folder = gym
        }
        let mobility = V8.Workout(name: "Mobility flow", typeRaw: WorkoutType.mobility.rawValue, isSaved: true, createdAt: .now)
        context.insert(mobility)

        let entry = V8.WorkoutExercise(position: 0, targetSets: 3)
        context.insert(entry)
        entry.exercise = squat
        entry.workout = mobility
        let session = V8.WorkoutSession(startedAt: .now)
        context.insert(session)
        session.workout = mobility
        session.endedAt = .now
        let set = V8.LoggedSet(index: 0, loggedAt: .now)
        context.insert(set)
        set.session = session
        set.entry = entry
        set.exercise = squat
        set.workout = mobility
        set.reps = 5
        try context.save()
        return url
    }

    @Test func foldersKeepTheirAlphabeticalOrder() throws {
        let container = try Persistence.makeContainer(at: try writeVersion8Store())
        let context = container.mainContext

        let workouts = try context.fetch(FetchDescriptor<Workout>(sortBy: WorkoutOrder.sort))
        #expect(workouts.allSatisfy { $0.folderPosition == 0 })
        #expect(workouts.filter { $0.folder?.name == "Gym days" }.map(\.name) == ["Lower body", "Upper push"])
        #expect(workouts.filter { $0.folder == nil }.map(\.name) == ["Mobility flow"])
        #expect(try context.fetch(FetchDescriptor<LoggedSet>()).first?.exercise?.key == "back-squat", "History comes along")
    }

    @Test func aMigratedFolderCanBeReordered() throws {
        let container = try Persistence.makeContainer(at: try writeVersion8Store())
        let context = container.mainContext
        let gym = try #require(try context.fetch(FetchDescriptor<WorkoutFolder>()).first)
        let ordered = gym.workouts.sorted(using: WorkoutOrder.sort)
        let upper = try #require(ordered.last)

        #expect(WorkoutOrder.move([upper.persistentModelID], to: gym, before: ordered.first?.persistentModelID,
                                  in: context) == .reordered)
        #expect(gym.workouts.sorted(using: WorkoutOrder.sort).map(\.name) == ["Upper push", "Lower body"])
    }
}
