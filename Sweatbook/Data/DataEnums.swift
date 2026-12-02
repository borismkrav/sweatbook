import Foundation

// Enums persisted as raw strings. SwiftData stores the raw value so predicates and migrations
// never depend on how Swift encodes an enum.

// MARK: - Workout type

/// What kind of workout something is. Maps onto the reserved workout-type marks (DESIGN.md §7).
nonisolated enum WorkoutType: String, CaseIterable, Hashable, Sendable, Codable {
    case strength, cardio, mobility

    var label: String {
        switch self {
        case .strength: String(localized: "Strength")
        case .cardio: String(localized: "Cardio")
        case .mobility: String(localized: "Mobility")
        }
    }

    var mark: SBWorkoutKind {
        switch self {
        case .strength: .strength
        case .cardio: .cardio
        case .mobility: .mobility
        }
    }
}

// MARK: - Exercise

/// The kind of equipment an exercise uses, independent of what's in the person's gym.
nonisolated enum EquipmentKind: String, CaseIterable, Hashable, Sendable, Codable {
    case barbell, dumbbell, kettlebell, machine, cable, band, bodyweight, other

    var label: String {
        switch self {
        case .barbell: String(localized: "Barbell")
        case .dumbbell: String(localized: "Dumbbell")
        case .kettlebell: String(localized: "Kettlebell")
        case .machine: String(localized: "Machine")
        case .cable: String(localized: "Cable")
        case .band: String(localized: "Band")
        case .bodyweight: String(localized: "Bodyweight")
        case .other: String(localized: "Other")
        }
    }
}

/// What gets logged for each set.
nonisolated enum TrackingType: String, CaseIterable, Hashable, Sendable, Codable {
    case weightReps, repsOnly, time, distance

    var label: String {
        switch self {
        case .weightReps: String(localized: "Weight × reps")
        case .repsOnly: String(localized: "Reps only")
        case .time: String(localized: "Time")
        case .distance: String(localized: "Distance")
        }
    }
}

/// Body region a muscle group belongs to, used to section long muscle-group lists.
nonisolated enum MuscleRegion: String, CaseIterable, Hashable, Sendable, Codable {
    case upperBody, lowerBody, core, conditioning

    var label: String {
        switch self {
        case .upperBody: String(localized: "Upper body")
        case .lowerBody: String(localized: "Lower body")
        case .core: String(localized: "Core")
        case .conditioning: String(localized: "Conditioning")
        }
    }
}

// MARK: - Equipment

/// How the person's own equipment is grouped on the Equipment screen, in screen order.
nonisolated enum EquipmentCategory: String, CaseIterable, Hashable, Sendable, Codable {
    case freeWeights, benches, machines, cardio, bodyweight, accessories, other

    var label: String {
        switch self {
        case .freeWeights: String(localized: "Free weights")
        case .benches: String(localized: "Benches & racks")
        case .machines: String(localized: "Machines")
        case .cardio: String(localized: "Cardio")
        case .bodyweight: String(localized: "Bodyweight")
        case .accessories: String(localized: "Accessories")
        case .other: String(localized: "Other")
        }
    }
}

// MARK: - Coach

nonisolated enum CoachConversationKind: String, CaseIterable, Hashable, Sendable, Codable {
    case workout, question, plan

    var label: String {
        switch self {
        case .workout: String(localized: "Workout")
        case .question: String(localized: "Question")
        case .plan: String(localized: "Plan")
        }
    }
}
