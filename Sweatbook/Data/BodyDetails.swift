import Foundation

// MARK: - Gender

/// How the person describes themselves, for Coach. Optional: leaving it unset is a real answer.
nonisolated enum Gender: String, CaseIterable, Sendable {
    case female
    case male

    var label: String {
        switch self {
        case .female: String(localized: "Female")
        case .male: String(localized: "Male")
        }
    }
}

// MARK: - Height

/// Heights are stored in centimeters and shown in the unit system the person picked: feet and
/// inches with pounds, centimeters with kilograms.
nonisolated enum BodyHeight {
    /// Nearest whole inch, so 180.34 cm reads 5 ft 11 in rather than 5 ft 10.99 in.
    static func feetAndInches(centimeters: Double) -> (feet: Int, inches: Int) {
        let inches = Int(Measurement(value: centimeters, unit: UnitLength.centimeters).converted(to: .inches).value.rounded())
        return (inches / 12, inches % 12)
    }

    static func centimeters(feet: Int, inches: Int) -> Double {
        Measurement(value: Double(feet * 12 + inches), unit: UnitLength.inches).converted(to: .centimeters).value
    }
}

// MARK: - Draft

/// The profile's age, gender, height and body weight as typed. Kept as text so a field the person
/// didn't touch is saved back as it was, even when the stored value doesn't round-trip through
/// the shown unit (a height saved in centimeters, then shown in feet and inches).
nonisolated struct BodyDetailsDraft: Equatable, Sendable {
    /// A typed value outside what a person can plausibly be. Saving waits until it's fixed.
    enum Problem: Equatable {
        case age, height, weight

        /// What to fix, shown under the details.
        var message: String {
            switch self {
            case .age: String(localized: "Check your age")
            case .height: String(localized: "Check your height")
            case .weight: String(localized: "Check your weight")
            }
        }
    }

    /// Age, gender, height and weight.
    static let fieldCount = 4
    static let ages = 10...120
    static let heightsCentimeters = 50.0...272.0
    static let bodyWeightsKilograms = 20.0...500.0

    let unit: WeightUnit
    var age: String
    var gender: Gender?
    /// Centimeters, or whole feet (with `heightInches`) when the unit uses feet and inches.
    var height: String
    var heightInches: String
    var weight: String
    private let locale: Locale

    init(unit: WeightUnit, ageYears: Int?, gender: Gender?, heightCentimeters: Double?, bodyWeightKilograms: Double?,
         locale: Locale = .current) {
        self.unit = unit
        self.locale = locale
        self.gender = gender
        age = ageYears.map(String.init) ?? ""
        if let heightCentimeters, unit.usesFeetAndInches {
            let parts = BodyHeight.feetAndInches(centimeters: heightCentimeters)
            height = String(parts.feet)
            heightInches = String(parts.inches)
        } else {
            height = heightCentimeters.map { String(Int($0.rounded())) } ?? ""
            heightInches = ""
        }
        weight = ""
        if let bodyWeightKilograms { weight = weightEntry.text(for: unit.displayWeight(fromKilograms: bodyWeightKilograms)) }
    }

    private var weightEntry: NumberEntry { .weight(unit: unit, locale: locale) }

    // MARK: Input

    /// Keeps each field to what it can hold: whole numbers for age and height, inches 0–11, and a
    /// weight with one decimal place. Run after every keystroke.
    mutating func sanitize() {
        age = Self.digits(age, maximumCount: 3)
        height = Self.digits(height, maximumCount: unit.usesFeetAndInches ? 1 : 3)
        var inches = Self.digits(heightInches, maximumCount: 2)
        if let value = Int(inches), value > 11 { inches.removeLast() }
        heightInches = inches
        weight = weightEntry.sanitized(weight)
    }

    private static func digits(_ text: String, maximumCount: Int) -> String {
        var digits = text.filter { $0.isASCII && $0.isNumber }
        while digits.count > 1, digits.first == "0" { digits.removeFirst() }
        return String(digits.prefix(maximumCount))
    }

    // MARK: Values

    var ageYears: Int? { Int(age) }

    var heightCentimeters: Double? {
        guard unit.usesFeetAndInches else { return Double(height) }
        guard !height.isEmpty || !heightInches.isEmpty else { return nil }
        return BodyHeight.centimeters(feet: Int(height) ?? 0, inches: Int(heightInches) ?? 0)
    }

    var bodyWeightKilograms: Double? { weightEntry.value(from: weight).map(unit.kilograms(fromDisplay:)) }

    /// The first field holding an implausible value, in form order; nil when every field is empty or fine.
    var problem: Problem? {
        if let ageYears, !Self.ages.contains(ageYears) { return .age }
        if let heightCentimeters, !Self.heightsCentimeters.contains(heightCentimeters) { return .height }
        if let bodyWeightKilograms, !Self.bodyWeightsKilograms.contains(bodyWeightKilograms) { return .weight }
        return nil
    }
}

// MARK: - Profile

extension UserProfile {
    /// The body details as the profile form opens with them, in the profile's unit.
    var bodyDetailsDraft: BodyDetailsDraft {
        BodyDetailsDraft(unit: unit, ageYears: ageYears, gender: gender, heightCentimeters: heightCentimeters,
                         bodyWeightKilograms: bodyWeightKilograms)
    }

    /// Stores the fields that changed since the form opened with `initial`. Untouched ones keep
    /// their exact stored value instead of the rounded one the form showed.
    func apply(_ draft: BodyDetailsDraft, openedWith initial: BodyDetailsDraft) {
        if draft.age != initial.age { ageYears = draft.ageYears }
        if draft.gender != initial.gender { gender = draft.gender }
        if draft.height != initial.height || draft.heightInches != initial.heightInches {
            heightCentimeters = draft.heightCentimeters
        }
        if draft.weight != initial.weight { bodyWeightKilograms = draft.bodyWeightKilograms }
    }
}

// MARK: - Completeness

extension UserProfile {
    /// How many of age, gender, height and weight are filled in, out of `BodyDetailsDraft.fieldCount`.
    var bodyDetailCount: Int {
        [ageYears != nil, gender != nil, heightCentimeters != nil, bodyWeightKilograms != nil].filter { $0 }.count
    }

    /// What Settings shows under the name: what Coach has to work with, so an empty profile
    /// reads as an invitation and a full one as done.
    var profileSummary: String {
        let hasGoals = !goals.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let count = bodyDetailCount
        if !hasGoals, count == 0 { return String(localized: "Add goals and body details") }
        let goalsPart = hasGoals ? String(localized: "Goals set") : String(localized: "No goals yet")
        let detailsPart = count == BodyDetailsDraft.fieldCount
            ? String(localized: "Details complete")
            : String(localized: "\(count) of \(BodyDetailsDraft.fieldCount) details")
        return "\(goalsPart) · \(detailsPart)"
    }
}

// MARK: - Goal suggestions

/// Starting points for the goals box, for someone who doesn't know what to write. Unit-free, so
/// they read right in pounds and kilograms.
nonisolated enum GoalSuggestion {
    static let all = [
        String(localized: "Build strength"),
        String(localized: "Run a 5K under 25 minutes"),
        String(localized: "Train four days a week"),
    ]

    /// `goals` with `suggestion` added on its own line.
    static func adding(_ suggestion: String, to goals: String) -> String {
        let trimmed = goals.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? suggestion : "\(trimmed)\n\(suggestion)"
    }

    /// The suggestions not already in `goals`.
    static func remaining(for goals: String) -> [String] {
        all.filter { !goals.localizedCaseInsensitiveContains($0) }
    }
}
