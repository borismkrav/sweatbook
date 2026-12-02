import Foundation

/// The library's muscle-group filter: any number of groups, none meaning every exercise.
struct MuscleGroupFilter: Equatable {
    private(set) var keys: Set<String> = []

    var isAll: Bool { keys.isEmpty }

    func includes(_ exercise: Exercise) -> Bool {
        guard !isAll else { return true }
        return exercise.muscleGroup.map { keys.contains($0.key) } ?? false
    }

    func contains(_ key: String) -> Bool { keys.contains(key) }

    mutating func toggle(_ key: String) {
        if keys.remove(key) == nil { keys.insert(key) }
    }

    mutating func clear() { keys.removeAll() }

    /// One group shows its name; several show only a count, so the row stays a short single line
    /// at every text size.
    func summary(in groups: [MuscleGroup]) -> String {
        switch keys.count {
        case 0:
            String(localized: "All")
        case 1:
            groups.first { keys.contains($0.key) }?.name ?? String(localized: "1 group")
        default:
            String(localized: "\(keys.count) groups")
        }
    }
}
