import Foundation

/// Decides whether an exercise can be done with the person's equipment.
///
/// With no equipment recorded, everything is available. An exercise tied to a specific item
/// follows that item's switch; otherwise its equipment kind needs a matching item that's on.
struct EquipmentFilter {
    let equipment: [Equipment]

    var isActive: Bool { !equipment.isEmpty }

    func isAvailable(_ exercise: Exercise) -> Bool {
        guard isActive else { return true }
        if let item = exercise.equipment { return item.isAvailable }
        let available = Set(equipment.filter(\.isAvailable).map(\.category))
        switch exercise.equipmentKind {
        case .bodyweight:
            return true
        case .barbell, .dumbbell, .kettlebell:
            return available.contains(.freeWeights)
        case .machine, .cable:
            return available.contains(.machines)
        case .band, .other:
            return !available.isDisjoint(with: [.accessories, .other, .freeWeights, .cardio])
        }
    }
}
