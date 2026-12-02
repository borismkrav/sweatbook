import Foundation

/// The built-in library: the fixed muscle-group list and common exercises for each group.
///
/// Keys are stable forever. Seeding inserts only keys that aren't in the store yet, so a later
/// version can add exercises without duplicating any, and people's edits to built-ins survive.
nonisolated enum LibrarySeed {
    struct Group: Sendable {
        let key: String
        let name: String
        let region: MuscleRegion
    }

    struct Item: Sendable {
        let key: String
        let name: String
        let group: String
        let equipment: EquipmentKind
        let tracking: TrackingType
    }

    // MARK: Muscle groups

    /// Split the way strength coaches program: legs by muscle, shoulders by head, back by region.
    static let groups: [Group] = [
        Group(key: "chest", name: String(localized: "Chest"), region: .upperBody),
        Group(key: "lats", name: String(localized: "Lats"), region: .upperBody),
        Group(key: "upper-back", name: String(localized: "Upper back"), region: .upperBody),
        Group(key: "lower-back", name: String(localized: "Lower back"), region: .upperBody),
        Group(key: "traps", name: String(localized: "Traps"), region: .upperBody),
        Group(key: "front-delts", name: String(localized: "Front delts"), region: .upperBody),
        Group(key: "side-delts", name: String(localized: "Side delts"), region: .upperBody),
        Group(key: "rear-delts", name: String(localized: "Rear delts"), region: .upperBody),
        Group(key: "biceps", name: String(localized: "Biceps"), region: .upperBody),
        Group(key: "triceps", name: String(localized: "Triceps"), region: .upperBody),
        Group(key: "forearms", name: String(localized: "Forearms"), region: .upperBody),
        Group(key: "quads", name: String(localized: "Quads"), region: .lowerBody),
        Group(key: "hamstrings", name: String(localized: "Hamstrings"), region: .lowerBody),
        Group(key: "glutes", name: String(localized: "Glutes"), region: .lowerBody),
        Group(key: "adductors", name: String(localized: "Adductors"), region: .lowerBody),
        Group(key: "abductors", name: String(localized: "Abductors"), region: .lowerBody),
        Group(key: "calves", name: String(localized: "Calves"), region: .lowerBody),
        Group(key: "abs", name: String(localized: "Abs"), region: .core),
        Group(key: "obliques", name: String(localized: "Obliques"), region: .core),
        Group(key: "cardio", name: String(localized: "Cardio"), region: .conditioning),
        Group(key: "mobility", name: String(localized: "Mobility"), region: .conditioning),
    ]

    // MARK: Exercises

    static let exercises: [Item] = chest + back + shoulders + arms + legs + core + conditioning

    private static func item(
        _ key: String, _ name: String, _ group: String, _ equipment: EquipmentKind, _ tracking: TrackingType = .weightReps
    ) -> Item {
        Item(key: key, name: name, group: group, equipment: equipment, tracking: tracking)
    }

    private static let chest: [Item] = [
        item("barbell-bench-press", String(localized: "Bench Press"), "chest", .barbell),
        item("incline-bench-press", String(localized: "Incline Bench Press"), "chest", .barbell),
        item("decline-bench-press", String(localized: "Decline Bench Press"), "chest", .barbell),
        item("dumbbell-bench-press", String(localized: "Dumbbell Bench Press"), "chest", .dumbbell),
        item("incline-dumbbell-press", String(localized: "Incline Dumbbell Press"), "chest", .dumbbell),
        item("dumbbell-fly", String(localized: "Dumbbell Fly"), "chest", .dumbbell),
        item("cable-fly", String(localized: "Cable Fly"), "chest", .cable),
        item("pec-deck", String(localized: "Pec Deck"), "chest", .machine),
        item("machine-chest-press", String(localized: "Machine Chest Press"), "chest", .machine),
        item("push-up", String(localized: "Push-Up"), "chest", .bodyweight, .repsOnly),
        item("chest-dip", String(localized: "Chest Dip"), "chest", .bodyweight, .repsOnly),
    ]

    private static let back: [Item] = [
        item("pull-up", String(localized: "Pull-Up"), "lats", .bodyweight, .repsOnly),
        item("chin-up", String(localized: "Chin-Up"), "lats", .bodyweight, .repsOnly),
        item("assisted-pull-up", String(localized: "Assisted Pull-Up"), "lats", .machine),
        item("lat-pulldown", String(localized: "Lat Pulldown"), "lats", .cable),
        item("close-grip-pulldown", String(localized: "Close-Grip Pulldown"), "lats", .cable),
        item("straight-arm-pulldown", String(localized: "Straight-Arm Pulldown"), "lats", .cable),
        item("dumbbell-pullover", String(localized: "Dumbbell Pullover"), "lats", .dumbbell),
        item("barbell-row", String(localized: "Barbell Row"), "upper-back", .barbell),
        item("pendlay-row", String(localized: "Pendlay Row"), "upper-back", .barbell),
        item("t-bar-row", String(localized: "T-Bar Row"), "upper-back", .barbell),
        item("seated-cable-row", String(localized: "Seated Cable Row"), "upper-back", .cable),
        item("single-arm-dumbbell-row", String(localized: "Single-Arm Dumbbell Row"), "upper-back", .dumbbell),
        item("chest-supported-row", String(localized: "Chest-Supported Row"), "upper-back", .dumbbell),
        item("machine-row", String(localized: "Machine Row"), "upper-back", .machine),
        item("deadlift", String(localized: "Deadlift"), "lower-back", .barbell),
        item("rack-pull", String(localized: "Rack Pull"), "lower-back", .barbell),
        item("good-morning", String(localized: "Good Morning"), "lower-back", .barbell),
        item("back-extension", String(localized: "Back Extension"), "lower-back", .bodyweight, .repsOnly),
        item("superman", String(localized: "Superman"), "lower-back", .bodyweight, .repsOnly),
        item("barbell-shrug", String(localized: "Barbell Shrug"), "traps", .barbell),
        item("dumbbell-shrug", String(localized: "Dumbbell Shrug"), "traps", .dumbbell),
        item("farmers-carry", String(localized: "Farmer’s Carry"), "traps", .dumbbell, .time),
    ]

    private static let shoulders: [Item] = [
        item("overhead-press", String(localized: "Overhead Press"), "front-delts", .barbell),
        item("seated-dumbbell-press", String(localized: "Seated Dumbbell Press"), "front-delts", .dumbbell),
        item("arnold-press", String(localized: "Arnold Press"), "front-delts", .dumbbell),
        item("push-press", String(localized: "Push Press"), "front-delts", .barbell),
        item("machine-shoulder-press", String(localized: "Machine Shoulder Press"), "front-delts", .machine),
        item("front-raise", String(localized: "Front Raise"), "front-delts", .dumbbell),
        item("landmine-press", String(localized: "Landmine Press"), "front-delts", .barbell),
        item("lateral-raise", String(localized: "Lateral Raise"), "side-delts", .dumbbell),
        item("cable-lateral-raise", String(localized: "Cable Lateral Raise"), "side-delts", .cable),
        item("machine-lateral-raise", String(localized: "Machine Lateral Raise"), "side-delts", .machine),
        item("upright-row", String(localized: "Upright Row"), "side-delts", .barbell),
        item("rear-delt-fly", String(localized: "Rear Delt Fly"), "rear-delts", .dumbbell),
        item("reverse-pec-deck", String(localized: "Reverse Pec Deck"), "rear-delts", .machine),
        item("face-pull", String(localized: "Face Pull"), "rear-delts", .cable),
        item("band-pull-apart", String(localized: "Band Pull-Apart"), "rear-delts", .band, .repsOnly),
    ]

    private static let arms: [Item] = [
        item("barbell-curl", String(localized: "Barbell Curl"), "biceps", .barbell),
        item("ez-bar-curl", String(localized: "EZ-Bar Curl"), "biceps", .barbell),
        item("dumbbell-curl", String(localized: "Dumbbell Curl"), "biceps", .dumbbell),
        item("hammer-curl", String(localized: "Hammer Curl"), "biceps", .dumbbell),
        item("incline-dumbbell-curl", String(localized: "Incline Dumbbell Curl"), "biceps", .dumbbell),
        item("concentration-curl", String(localized: "Concentration Curl"), "biceps", .dumbbell),
        item("preacher-curl", String(localized: "Preacher Curl"), "biceps", .barbell),
        item("cable-curl", String(localized: "Cable Curl"), "biceps", .cable),
        item("machine-bicep-curl", String(localized: "Machine Bicep Curl"), "biceps", .machine),
        item("triceps-pushdown", String(localized: "Triceps Pushdown"), "triceps", .cable),
        item("overhead-cable-extension", String(localized: "Overhead Cable Extension"), "triceps", .cable),
        item("skull-crusher", String(localized: "Skull Crusher"), "triceps", .barbell),
        item("close-grip-bench-press", String(localized: "Close-Grip Bench Press"), "triceps", .barbell),
        item("overhead-dumbbell-extension", String(localized: "Overhead Dumbbell Extension"), "triceps", .dumbbell),
        item("triceps-kickback", String(localized: "Triceps Kickback"), "triceps", .dumbbell),
        item("machine-triceps-extension", String(localized: "Machine Triceps Extension"), "triceps", .machine),
        item("bench-dip", String(localized: "Bench Dip"), "triceps", .bodyweight, .repsOnly),
        item("wrist-curl", String(localized: "Wrist Curl"), "forearms", .dumbbell),
        item("reverse-wrist-curl", String(localized: "Reverse Wrist Curl"), "forearms", .dumbbell),
        item("reverse-curl", String(localized: "Reverse Curl"), "forearms", .barbell),
        item("dead-hang", String(localized: "Dead Hang"), "forearms", .bodyweight, .time),
    ]

    private static let legs: [Item] = [
        item("back-squat", String(localized: "Back Squat"), "quads", .barbell),
        item("front-squat", String(localized: "Front Squat"), "quads", .barbell),
        item("goblet-squat", String(localized: "Goblet Squat"), "quads", .dumbbell),
        item("leg-press", String(localized: "Leg Press"), "quads", .machine),
        item("hack-squat", String(localized: "Hack Squat"), "quads", .machine),
        item("leg-extension", String(localized: "Leg Extension"), "quads", .machine),
        item("bulgarian-split-squat", String(localized: "Bulgarian Split Squat"), "quads", .dumbbell),
        item("walking-lunge", String(localized: "Walking Lunge"), "quads", .dumbbell),
        item("step-up", String(localized: "Step-Up"), "quads", .dumbbell),
        item("romanian-deadlift", String(localized: "Romanian Deadlift"), "hamstrings", .barbell),
        item("single-leg-romanian-deadlift", String(localized: "Single-Leg Romanian Deadlift"), "hamstrings", .dumbbell),
        item("lying-leg-curl", String(localized: "Lying Leg Curl"), "hamstrings", .machine),
        item("seated-leg-curl", String(localized: "Seated Leg Curl"), "hamstrings", .machine),
        item("nordic-curl", String(localized: "Nordic Curl"), "hamstrings", .bodyweight, .repsOnly),
        item("kettlebell-swing", String(localized: "Kettlebell Swing"), "hamstrings", .kettlebell),
        item("hip-thrust", String(localized: "Hip Thrust"), "glutes", .barbell),
        item("glute-bridge", String(localized: "Glute Bridge"), "glutes", .bodyweight, .repsOnly),
        item("sumo-deadlift", String(localized: "Sumo Deadlift"), "glutes", .barbell),
        item("cable-glute-kickback", String(localized: "Cable Glute Kickback"), "glutes", .cable),
        item("machine-glute-kickback", String(localized: "Machine Glute Kickback"), "glutes", .machine),
        item("hip-adduction", String(localized: "Hip Adduction"), "adductors", .machine),
        item("copenhagen-plank", String(localized: "Copenhagen Plank"), "adductors", .bodyweight, .time),
        item("cossack-squat", String(localized: "Cossack Squat"), "adductors", .bodyweight, .repsOnly),
        item("hip-abduction", String(localized: "Hip Abduction"), "abductors", .machine),
        item("cable-hip-abduction", String(localized: "Cable Hip Abduction"), "abductors", .cable),
        item("banded-lateral-walk", String(localized: "Banded Lateral Walk"), "abductors", .band, .repsOnly),
        item("standing-calf-raise", String(localized: "Standing Calf Raise"), "calves", .machine),
        item("seated-calf-raise", String(localized: "Seated Calf Raise"), "calves", .machine),
        item("leg-press-calf-raise", String(localized: "Leg Press Calf Raise"), "calves", .machine),
        item("single-leg-calf-raise", String(localized: "Single-Leg Calf Raise"), "calves", .dumbbell),
    ]

    private static let core: [Item] = [
        item("plank", String(localized: "Plank"), "abs", .bodyweight, .time),
        item("crunch", String(localized: "Crunch"), "abs", .bodyweight, .repsOnly),
        item("cable-crunch", String(localized: "Cable Crunch"), "abs", .cable),
        item("hanging-leg-raise", String(localized: "Hanging Leg Raise"), "abs", .bodyweight, .repsOnly),
        item("ab-wheel-rollout", String(localized: "Ab Wheel Rollout"), "abs", .other, .repsOnly),
        item("dead-bug", String(localized: "Dead Bug"), "abs", .bodyweight, .repsOnly),
        item("mountain-climber", String(localized: "Mountain Climber"), "abs", .bodyweight, .time),
        item("side-plank", String(localized: "Side Plank"), "obliques", .bodyweight, .time),
        item("russian-twist", String(localized: "Russian Twist"), "obliques", .bodyweight, .repsOnly),
        item("pallof-press", String(localized: "Pallof Press"), "obliques", .cable),
        item("cable-woodchopper", String(localized: "Cable Woodchopper"), "obliques", .cable),
        item("bicycle-crunch", String(localized: "Bicycle Crunch"), "obliques", .bodyweight, .repsOnly),
    ]

    private static let conditioning: [Item] = [
        item("run", String(localized: "Run"), "cardio", .bodyweight, .distance),
        item("treadmill-run", String(localized: "Treadmill Run"), "cardio", .machine, .distance),
        item("walk", String(localized: "Walk"), "cardio", .bodyweight, .distance),
        item("cycling", String(localized: "Cycling"), "cardio", .other, .distance),
        item("stationary-bike", String(localized: "Stationary Bike"), "cardio", .machine, .time),
        item("rowing-machine", String(localized: "Rowing Machine"), "cardio", .machine, .distance),
        item("elliptical", String(localized: "Elliptical"), "cardio", .machine, .time),
        item("stair-climber", String(localized: "Stair Climber"), "cardio", .machine, .time),
        item("swim", String(localized: "Swim"), "cardio", .other, .distance),
        item("jump-rope", String(localized: "Jump Rope"), "cardio", .other, .time),
        item("burpee", String(localized: "Burpee"), "cardio", .bodyweight, .repsOnly),
        item("worlds-greatest-stretch", String(localized: "World’s Greatest Stretch"), "mobility", .bodyweight, .repsOnly),
        item("hip-flexor-stretch", String(localized: "Hip Flexor Stretch"), "mobility", .bodyweight, .time),
        item("couch-stretch", String(localized: "Couch Stretch"), "mobility", .bodyweight, .time),
        item("pigeon-stretch", String(localized: "Pigeon Stretch"), "mobility", .bodyweight, .time),
        item("hamstring-stretch", String(localized: "Hamstring Stretch"), "mobility", .bodyweight, .time),
        item("deep-squat-hold", String(localized: "Deep Squat Hold"), "mobility", .bodyweight, .time),
        item("childs-pose", String(localized: "Child’s Pose"), "mobility", .bodyweight, .time),
        item("cat-cow", String(localized: "Cat-Cow"), "mobility", .bodyweight, .repsOnly),
        item("thoracic-rotation", String(localized: "Thoracic Rotation"), "mobility", .bodyweight, .repsOnly),
        item("shoulder-dislocate", String(localized: "Shoulder Dislocate"), "mobility", .band, .repsOnly),
        item("foam-rolling", String(localized: "Foam Rolling"), "mobility", .other, .time),
    ]
}
