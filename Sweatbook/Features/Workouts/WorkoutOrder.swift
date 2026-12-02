import Foundation
import SwiftData

/// Where saved workouts sit on Workouts: in a folder (or No folder), in the order the person
/// dragged them into. A workout that arrives from another folder goes to the top, where it's seen.
enum WorkoutOrder {
    /// What a move changed, so the screen can give the matching feedback.
    enum Change {
        /// Workouts swapped places within their folder.
        case reordered
        /// At least one workout changed folder.
        case refiled
    }

    /// The order Workouts lists a folder in, for `@Query` and fetches.
    static let sort = [SortDescriptor(\Workout.folderPosition), SortDescriptor(\Workout.name)]

    /// Moves the workouts with `ids` into `folder` (nil = No folder). Ones already there go just
    /// before `destination` (nil = the end), keeping their order; ones from another folder go to
    /// the top. The whole folder is renumbered, including workouts a type filter hides.
    /// - Returns: What changed, or nil when nothing did (dropped back where it was).
    @discardableResult
    static func move(_ ids: [PersistentIdentifier], to folder: WorkoutFolder?, before destination: PersistentIdentifier?,
                     in context: ModelContext) -> Change? {
        let moving: [Workout] = ids.compactMap { context.registeredModel(for: $0) }
        guard !moving.isEmpty else { return nil }
        let isArriving = moving.contains { !isFiled($0, in: folder) }
        // Dropped back onto itself: nothing moves.
        if !isArriving, let destination, ids.contains(destination) { return nil }
        let members = workouts(in: folder, context: context)
        var reordered = members.filter { !ids.contains($0.persistentModelID) }
        let insertion = isArriving ? reordered.startIndex
            : destination.flatMap { id in reordered.firstIndex { $0.persistentModelID == id } } ?? reordered.endIndex
        reordered.insert(contentsOf: moving, at: insertion)
        guard isArriving || reordered.map(\.persistentModelID) != members.map(\.persistentModelID) else { return nil }

        for (position, workout) in reordered.enumerated() {
            if workout.folderPosition != position { workout.folderPosition = position }
            if !isFiled(workout, in: folder) { workout.folder = folder }
        }
        return isArriving ? .refiled : .reordered
    }

    /// Files one workout at the top of `folder`, as the Move to folder sheet does.
    static func file(_ workout: Workout, in folder: WorkoutFolder?) {
        guard let context = workout.modelContext else { return }
        move([workout.persistentModelID], to: folder, before: nil, in: context)
    }

    /// The saved workouts in `folder` (nil = No folder), in order.
    private static func workouts(in folder: WorkoutFolder?, context: ModelContext) -> [Workout] {
        let filed: [Workout]
        if let folder {
            filed = folder.workouts
        } else {
            let descriptor = FetchDescriptor<Workout>(predicate: #Predicate { $0.folder == nil })
            filed = (try? context.fetch(descriptor)) ?? []
        }
        return filed.filter { $0.isSaved && !$0.isArchived }.sorted(using: sort)
    }

    private static func isFiled(_ workout: Workout, in folder: WorkoutFolder?) -> Bool {
        workout.folder?.persistentModelID == folder?.persistentModelID
    }
}
