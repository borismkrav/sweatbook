import Foundation
import SwiftData
import Testing
@testable import Sweatbook

@MainActor
struct WorkoutOrderTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try Persistence.makeInMemoryContainer()
    }

    private func workout(_ name: String, in folder: WorkoutFolder?) -> Workout {
        let workout = Workout(name: name, type: .strength)
        context.insert(workout)
        workout.folder = folder
        return workout
    }

    /// Names in a folder as Workouts lists them.
    private func names(in folder: WorkoutFolder?) throws -> [String] {
        let all = try context.fetch(FetchDescriptor<Workout>(sortBy: WorkoutOrder.sort))
        return all.filter { $0.folder?.persistentModelID == folder?.persistentModelID }.map(\.name)
    }

    @Test func aFolderStartsAlphabetical() throws {
        let gym = WorkoutFolder(name: "Gym days")
        context.insert(gym)
        _ = workout("Upper push", in: gym)
        _ = workout("Lower body", in: gym)
        #expect(try names(in: gym) == ["Lower body", "Upper push"])
    }

    @Test func draggingWithinAFolderReordersIt() throws {
        let gym = WorkoutFolder(name: "Gym days")
        context.insert(gym)
        let arms = workout("Arms", in: gym)
        let back = workout("Back", in: gym)
        let core = workout("Core", in: gym)

        #expect(WorkoutOrder.move([core.persistentModelID], to: gym, before: arms.persistentModelID, in: context) == .reordered)
        #expect(try names(in: gym) == ["Core", "Arms", "Back"])

        #expect(WorkoutOrder.move([core.persistentModelID], to: gym, before: nil, in: context) == .reordered)
        #expect(try names(in: gym) == ["Arms", "Back", "Core"])
        #expect(back.folderPosition == 1)
    }

    @Test func droppingBackInPlaceChangesNothing() throws {
        let gym = WorkoutFolder(name: "Gym days")
        context.insert(gym)
        let arms = workout("Arms", in: gym)
        let back = workout("Back", in: gym)

        #expect(WorkoutOrder.move([arms.persistentModelID], to: gym, before: back.persistentModelID, in: context) == nil)
        #expect(WorkoutOrder.move([arms.persistentModelID], to: gym, before: arms.persistentModelID, in: context) == nil)
        #expect(try names(in: gym) == ["Arms", "Back"])
    }

    @Test func aWorkoutFromAnotherFolderGoesToTheTop() throws {
        let gym = WorkoutFolder(name: "Gym days")
        let running = WorkoutFolder(name: "Running")
        context.insert(gym)
        context.insert(running)
        let arms = workout("Arms", in: gym)
        _ = workout("Back", in: gym)
        let tempo = workout("Tempo run", in: running)

        // Dropped between Arms and Back, it still lands first.
        #expect(WorkoutOrder.move([tempo.persistentModelID], to: gym, before: arms.persistentModelID, in: context) == .refiled)
        #expect(tempo.folder === gym)
        #expect(try names(in: gym) == ["Tempo run", "Arms", "Back"])
        #expect(try names(in: running).isEmpty)
    }

    @Test func noFolderReordersAndTakesWorkoutsAtTheTop() throws {
        let gym = WorkoutFolder(name: "Gym days")
        context.insert(gym)
        let mobility = workout("Mobility", in: nil)
        let yoga = workout("Yoga", in: nil)
        let arms = workout("Arms", in: gym)

        #expect(WorkoutOrder.move([yoga.persistentModelID], to: nil, before: mobility.persistentModelID, in: context) == .reordered)
        #expect(try names(in: nil) == ["Yoga", "Mobility"])

        #expect(WorkoutOrder.move([arms.persistentModelID], to: nil, before: nil, in: context) == .refiled)
        #expect(arms.folder == nil)
        #expect(try names(in: nil) == ["Arms", "Yoga", "Mobility"])
    }

    @Test func theMoveSheetFilesAtTheTop() throws {
        let gym = WorkoutFolder(name: "Gym days")
        context.insert(gym)
        _ = workout("Arms", in: gym)
        let yoga = workout("Yoga", in: nil)

        WorkoutOrder.file(yoga, in: gym)
        #expect(try names(in: gym) == ["Yoga", "Arms"])
    }

    @Test func archivedAndUnsavedWorkoutsDontTakeAPlace() throws {
        let gym = WorkoutFolder(name: "Gym days")
        context.insert(gym)
        let archived = workout("Archived", in: gym)
        archived.isArchived = true
        let arms = workout("Arms", in: gym)
        let back = workout("Back", in: gym)

        WorkoutOrder.move([back.persistentModelID], to: gym, before: arms.persistentModelID, in: context)
        #expect(back.folderPosition == 0)
        #expect(arms.folderPosition == 1)
    }
}
