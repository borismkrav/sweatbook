import Foundation
import SwiftData

/// The common gym equipment people pick from on Add equipment.
///
/// Reference data, never seeded into the store: the Equipment table stays empty until the person
/// adds something, because an empty table is what turns equipment filtering off. Names match the
/// canvas and sample data, so an item someone already has is recognised by name.
nonisolated enum EquipmentCatalog {
    struct Item: Identifiable, Sendable {
        let key: String
        let name: String
        let category: EquipmentCategory

        var id: String { key }
    }

    struct Section: Identifiable, Sendable {
        let category: EquipmentCategory
        let items: [Item]

        var id: EquipmentCategory { category }
    }

    // MARK: Search

    /// Catalog items whose name contains `query`, grouped by category in screen order. An empty
    /// query returns everything.
    static func sections(matching query: String) -> [Section] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = query.isEmpty ? items : items.filter { $0.name.localizedStandardContains(query) }
        let byCategory = Dictionary(grouping: matches, by: \.category)
        return EquipmentCategory.allCases.compactMap { category in
            byCategory[category].map { Section(category: category, items: $0) }
        }
    }

    // MARK: Adding

    /// Inserts the picked items the gym doesn't have yet and returns how many were added.
    /// Kept here, not in the view, so a double tap or a stale screen can't add duplicates.
    @MainActor @discardableResult
    static func add(_ keys: Set<String>, to context: ModelContext, existing: [Equipment]) -> Int {
        var owned = EquipmentNames(existing.map(\.name))
        var added = 0
        for item in items where keys.contains(item.key) && !owned.contains(item.name) {
            context.insert(Equipment(name: item.name, category: item.category))
            owned.insert(item.name)
            added += 1
        }
        return added
    }

    // MARK: Items

    /// Keys are stable; names are what people call the thing on a gym floor.
    static let items: [Item] = freeWeights + benches + machines + cardio + bodyweight + accessories

    private static func item(_ key: String, _ name: String, _ category: EquipmentCategory) -> Item {
        Item(key: key, name: name, category: category)
    }

    private static let freeWeights: [Item] = [
        item("barbell", String(localized: "Barbell + plates"), .freeWeights),
        item("dumbbells", String(localized: "Dumbbells"), .freeWeights),
        item("adjustable-dumbbells", String(localized: "Adjustable dumbbells"), .freeWeights),
        item("kettlebell", String(localized: "Kettlebell"), .freeWeights),
        item("ez-bar", String(localized: "EZ curl bar"), .freeWeights),
        item("trap-bar", String(localized: "Trap bar"), .freeWeights),
        item("fixed-barbells", String(localized: "Fixed-weight barbells"), .freeWeights),
        item("medicine-ball", String(localized: "Medicine ball"), .freeWeights),
        item("slam-ball", String(localized: "Slam ball"), .freeWeights),
        item("sandbag", String(localized: "Sandbag"), .freeWeights),
        item("landmine", String(localized: "Landmine"), .freeWeights),
    ]

    private static let benches: [Item] = [
        item("flat-bench", String(localized: "Flat bench"), .benches),
        item("adjustable-bench", String(localized: "Adjustable bench"), .benches),
        item("decline-bench", String(localized: "Decline bench"), .benches),
        item("squat-rack", String(localized: "Squat rack"), .benches),
        item("power-rack", String(localized: "Power rack"), .benches),
        item("preacher-bench", String(localized: "Preacher curl bench"), .benches),
        item("back-extension", String(localized: "Back extension bench"), .benches),
        item("ghd", String(localized: "Glute-ham developer"), .benches),
        item("plyo-box", String(localized: "Plyo box"), .benches),
    ]

    private static let machines: [Item] = [
        item("cable-station", String(localized: "Cable station"), .machines),
        item("smith-machine", String(localized: "Smith machine"), .machines),
        item("lat-pulldown", String(localized: "Lat pulldown"), .machines),
        item("seated-row", String(localized: "Seated cable row"), .machines),
        item("leg-press", String(localized: "Leg press"), .machines),
        item("hack-squat", String(localized: "Hack squat"), .machines),
        item("leg-extension", String(localized: "Leg extension"), .machines),
        item("lying-leg-curl", String(localized: "Lying leg curl"), .machines),
        item("seated-leg-curl", String(localized: "Seated leg curl"), .machines),
        item("hip-adduction", String(localized: "Hip adduction machine"), .machines),
        item("hip-abduction", String(localized: "Hip abduction machine"), .machines),
        item("hip-thrust-machine", String(localized: "Hip thrust machine"), .machines),
        item("calf-raise", String(localized: "Calf raise machine"), .machines),
        item("chest-press", String(localized: "Chest press machine"), .machines),
        item("pec-deck", String(localized: "Pec deck"), .machines),
        item("shoulder-press", String(localized: "Shoulder press machine"), .machines),
        item("assisted-pull-up", String(localized: "Assisted pull-up machine"), .machines),
        item("ab-crunch", String(localized: "Ab crunch machine"), .machines),
    ]

    private static let cardio: [Item] = [
        item("treadmill", String(localized: "Treadmill"), .cardio),
        item("stationary-bike", String(localized: "Stationary bike"), .cardio),
        item("air-bike", String(localized: "Air bike"), .cardio),
        item("rowing-machine", String(localized: "Rowing machine"), .cardio),
        item("elliptical", String(localized: "Elliptical"), .cardio),
        item("stair-climber", String(localized: "Stair climber"), .cardio),
        item("ski-erg", String(localized: "Ski erg"), .cardio),
    ]

    private static let bodyweight: [Item] = [
        item("pull-up-bar", String(localized: "Pull-up bar"), .bodyweight),
        item("dip-station", String(localized: "Dip station"), .bodyweight),
        item("rings", String(localized: "Gymnastic rings"), .bodyweight),
        item("parallettes", String(localized: "Parallettes"), .bodyweight),
        item("suspension-trainer", String(localized: "Suspension trainer"), .bodyweight),
    ]

    private static let accessories: [Item] = [
        item("jump-rope", String(localized: "Jump rope"), .accessories),
        item("resistance-bands", String(localized: "Resistance bands"), .accessories),
        item("mini-bands", String(localized: "Mini bands"), .accessories),
        item("ab-wheel", String(localized: "Ab wheel"), .accessories),
        item("stability-ball", String(localized: "Stability ball"), .accessories),
        item("foam-roller", String(localized: "Foam roller"), .accessories),
        item("exercise-mat", String(localized: "Exercise mat"), .accessories),
        item("battle-ropes", String(localized: "Battle ropes"), .accessories),
        item("weighted-vest", String(localized: "Weighted vest"), .accessories),
        item("ankle-weights", String(localized: "Ankle weights"), .accessories),
        item("sled", String(localized: "Sled"), .accessories),
        item("agility-ladder", String(localized: "Agility ladder"), .accessories),
    ]
}

/// Equipment names compared the way people read them: case, accents and stray spaces don't count.
nonisolated struct EquipmentNames {
    private var normalized: Set<String>

    init(_ names: some Sequence<String>) {
        normalized = Set(names.map(Self.normalize))
    }

    func contains(_ name: String) -> Bool {
        normalized.contains(Self.normalize(name))
    }

    mutating func insert(_ name: String) {
        normalized.insert(Self.normalize(name))
    }

    private static func normalize(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
    }
}
