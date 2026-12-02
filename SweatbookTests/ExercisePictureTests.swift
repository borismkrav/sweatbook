import Foundation
import SwiftData
import Testing
@testable import Sweatbook

@MainActor
struct ExercisePictureTests {
    @Test func everySeededMuscleGroupHasABodyMap() {
        let seeded = Set(LibrarySeed.groups.map(\.key))
        let drawn = Set(SBMuscleGroup.allCases.map(\.rawValue))
        #expect(seeded == drawn)
    }

    @Test func storedGroupsMapToTheirBodyMap() throws {
        let container = try Persistence.makeInMemoryContainer()
        let groups = try container.mainContext.fetch(FetchDescriptor<MuscleGroup>())
        #expect(!groups.isEmpty)
        for group in groups {
            #expect(group.pictureGroup?.rawValue == group.key)
        }
    }

    @Test func colorFollowsTheWorkoutType() {
        #expect(SBMuscleGroup.chest.kind == .strength)
        #expect(SBMuscleGroup.cardio.kind == .cardio)
        #expect(SBMuscleGroup.mobility.kind == .mobility)
    }

    @Test func thumbnailGrowsWithTextUpToTheRowLimit() {
        #expect(ExerciseThumbnail.length(scaled: SBSize.Thumbnail.row) == SBSize.Thumbnail.row)
        #expect(ExerciseThumbnail.length(scaled: SBSize.Thumbnail.rowMax * 2) == SBSize.Thumbnail.rowMax)
    }

    @Test func customExercisesAreNeverLookedUpInTheAssetCatalog() {
        let custom = Exercise(name: "Sled push", muscleGroup: nil, equipmentKind: .other, tracking: .distance)
        #expect(custom.bundledPhoto == nil)
    }
}
