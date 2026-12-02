import Foundation

/// The person's unit system. Weights are always stored in kilograms and distances in meters;
/// this only changes what is shown and how much a stepper moves.
nonisolated enum WeightUnit: String, CaseIterable, Hashable, Sendable, Codable {
    case pounds = "lb"
    case kilograms = "kg"

    var mass: UnitMass { self == .pounds ? .pounds : .kilograms }
    /// Distances follow the weight unit: pounds pair with miles, kilograms with kilometers.
    var distance: UnitLength { self == .pounds ? .miles : .kilometers }

    var symbol: String { self == .pounds ? "lb" : "kg" }
    var distanceSymbol: String { self == .pounds ? "mi" : "km" }
    /// Heights follow the weight unit too: feet and inches with pounds, centimeters with kilograms.
    var usesFeetAndInches: Bool { self == .pounds }

    /// One stepper press: fine enough for micro-plates (1.25 lb or 0.25 kg a side) and dumbbell
    /// jumps. Bigger jumps are typed in the weight entry sheet.
    var weightStep: Double { self == .pounds ? 2.5 : 0.5 }
    var distanceStep: Double { 0.1 }

    // MARK: Conversion

    func displayWeight(fromKilograms kilograms: Double) -> Double {
        Self.rounded(Measurement(value: kilograms, unit: UnitMass.kilograms).converted(to: mass).value)
    }

    func kilograms(fromDisplay value: Double) -> Double {
        Measurement(value: value, unit: mass).converted(to: .kilograms).value
    }

    func displayDistance(fromMeters meters: Double) -> Double {
        Self.rounded(Measurement(value: meters, unit: UnitLength.meters).converted(to: distance).value, places: 2)
    }

    func meters(fromDisplay value: Double) -> Double {
        Measurement(value: value, unit: distance).converted(to: .meters).value
    }

    /// Display values are rounded so a stored 39.916 kg (88 lb) shows as 88, not 87.99999.
    private static func rounded(_ value: Double, places: Int = 1) -> Double {
        let factor = pow(10, Double(places))
        return (value * factor).rounded() / factor
    }
}

// MARK: - Formatting

nonisolated enum Format {
    /// "87.5" — a weight in the display unit without its symbol, for "87.5 × 5".
    static func weightNumber(kilograms: Double, unit: WeightUnit) -> String {
        unit.displayWeight(fromKilograms: kilograms).formatted(.number.precision(.fractionLength(0...1)))
    }

    /// "87.5 lb"
    static func weight(kilograms: Double, unit: WeightUnit) -> String {
        "\(weightNumber(kilograms: kilograms, unit: unit)) \(unit.symbol)"
    }

    /// "5.2 mi"
    static func distance(meters: Double, unit: WeightUnit) -> String {
        let value = unit.displayDistance(fromMeters: meters).formatted(.number.precision(.fractionLength(0...2)))
        return "\(value) \(unit.distanceSymbol)"
    }

    /// "180 cm", or "5 ft 11 in" when the unit uses feet and inches.
    static func height(centimeters: Double, unit: WeightUnit) -> String {
        let style = Measurement<UnitLength>.FormatStyle(width: .abbreviated, usage: .asProvided)
        guard unit.usesFeetAndInches else {
            return Measurement(value: centimeters.rounded(), unit: UnitLength.centimeters).formatted(style)
        }
        let parts = BodyHeight.feetAndInches(centimeters: centimeters)
        let feet = Measurement(value: Double(parts.feet), unit: UnitLength.feet).formatted(style)
        let inches = Measurement(value: Double(parts.inches), unit: UnitLength.inches).formatted(style)
        return "\(feet) \(inches)"
    }

    /// "01:30" — mono timers and rest durations.
    static func clock(seconds: Int) -> String {
        Duration.seconds(max(0, seconds)).formatted(.time(pattern: .minuteSecond(padMinuteToLength: 2)))
    }

    /// "12:34", or "1:02:03" from an hour on — the workout stopwatch.
    static func stopwatch(seconds: Int) -> String {
        let duration = Duration.seconds(max(0, seconds))
        return seconds >= 3600
            ? duration.formatted(.time(pattern: .hourMinuteSecond))
            : duration.formatted(.time(pattern: .minuteSecond(padMinuteToLength: 2)))
    }

    /// "12 minutes, 34 seconds" — spoken form of a timer for VoiceOver.
    static func spokenDuration(seconds: Int) -> String {
        Duration.seconds(max(0, seconds)).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
    }

    /// "No rest" or "01:30". Zero rest is a real choice (supersets, circuits), not an empty timer.
    static func rest(seconds: Int) -> String {
        seconds > 0 ? clock(seconds: seconds) : String(localized: "No rest")
    }

    /// "52 min"
    static func minutes(_ minutes: Int) -> String {
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.minutes], width: .abbreviated))
    }

    /// One logged or target set as shown in set lists: "87.5 × 5", "× 12", "00:45", "3.1 mi".
    static func setValue(
        tracking: TrackingType, weightKilograms: Double?, reps: Int?, seconds: Int?, meters: Double?, unit: WeightUnit
    ) -> String {
        switch tracking {
        case .weightReps:
            let weight = weightKilograms.map { weightNumber(kilograms: $0, unit: unit) } ?? "0"
            return "\(weight) × \(reps ?? 0)"
        case .repsOnly:
            return "× \(reps ?? 0)"
        case .time:
            return clock(seconds: seconds ?? 0)
        case .distance:
            return distance(meters: meters ?? 0, unit: unit)
        }
    }
}
