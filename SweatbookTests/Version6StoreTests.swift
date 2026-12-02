import Foundation
import SwiftData
import Testing
@testable import Sweatbook

/// Opens `Fixtures/SchemaV6.store`, a store written by the app at schema version 6 with the
/// sample data, the way the app opens its own. If the frozen models in `SchemaV6Models.swift`
/// drifted from what version 6 stored, SwiftData wouldn't recognise the store and this would fail
/// the way a real install would fail at launch.
@MainActor
struct Version6StoreTests {
    private final class BundleToken {}

    /// A copy of the fixture in its own folder, so the migration never touches the original.
    private func copyOfVersion6Store() throws -> URL {
        let bundle = Bundle(for: BundleToken.self)
        let fixture = try #require(
            bundle.url(forResource: "SchemaV6", withExtension: "store")
                ?? bundle.url(forResource: "SchemaV6", withExtension: "store", subdirectory: "Fixtures")
        )
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "Sweatbook.store")
        try FileManager.default.copyItem(at: fixture, to: url)
        return url
    }

    @Test func aVersion6StoreOpensWithItsWorkoutsAndHistory() throws {
        let container = try Persistence.makeContainer(at: try copyOfVersion6Store())
        let context = container.mainContext

        let entries = try context.fetch(FetchDescriptor<WorkoutExercise>())
        #expect(entries.count == 17)
        #expect(try context.fetchCount(FetchDescriptor<LoggedSet>()) == 27)
        #expect(entries.contains { $0.restSeconds == 75 }, "Values stored by version 6 come through")
        #expect(entries.allSatisfy { $0.setTargetsData == nil && $0.groupKey == nil && $0.note.isEmpty })
        #expect(entries.allSatisfy { $0.setTargets.count == $0.targetSets })
    }

    @Test func aMigratedStoreKeepsNewSetPlans() throws {
        let url = try copyOfVersion6Store()
        let plan = [SetTarget(reps: 8, weightKilograms: 100), SetTarget(kind: .drop, reps: 8, weightKilograms: 80)]
        do {
            let container = try Persistence.makeContainer(at: url)
            let entry = try #require(try container.mainContext.fetch(FetchDescriptor<WorkoutExercise>()).first)
            entry.setTargets = plan
            entry.groupKey = "A"
            try container.mainContext.save()
        }

        let reopened = try Persistence.makeContainer(at: url)
        let entries = try reopened.mainContext.fetch(FetchDescriptor<WorkoutExercise>())
        #expect(entries.contains { $0.setTargets == plan && $0.groupKey == "A" })
    }
}
