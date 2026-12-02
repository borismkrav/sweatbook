import SwiftUI

// MARK: - Input

/// One number typed instead of stepped to: what it's called, how it's typed and which values make
/// sense. Values are in display units (pounds, miles, seconds); callers convert to what they store.
nonisolated struct NumberEntry: Sendable {
    enum Style: Sendable, Equatable {
        /// Digits only: sets, reps.
        case whole(maximumDigits: Int)
        /// Digits and one separator. Capped to what the app shows, so a typo can't log 92 000 kg.
        case decimal(maximumWholeDigits: Int, fractionDigits: Int)
        /// Digits fill in from the right like a kitchen timer ("130" reads 1:30), up to 99:59:59,
        /// so a time is typed on the number pad without reaching for a colon.
        case duration
    }

    static let maximumDurationDigits = 6

    let title: String
    /// The primary button once a valid number is typed: "Set weight".
    let actionTitle: String
    /// The primary button while the field is empty: "Enter a weight".
    let emptyTitle: String
    /// Names the field for UI tests: "weight" gives "weight-entry".
    let identifier: String
    let style: Style
    let range: ClosedRange<Double>
    /// Shown after the field ("kg", "mi"); nil for counts and times.
    let unitSymbol: String?
    let separator: String
    private let locale: Locale

    init(title: String, actionTitle: String, emptyTitle: String, identifier: String, style: Style,
         range: ClosedRange<Double>, unitSymbol: String? = nil, locale: Locale = .current) {
        self.title = title
        self.actionTitle = actionTitle
        self.emptyTitle = emptyTitle
        self.identifier = identifier
        self.style = style
        self.range = range
        self.unitSymbol = unitSymbol
        self.locale = locale
        separator = locale.decimalSeparator ?? "."
    }

    // MARK: Fields

    static func weight(unit: WeightUnit, locale: Locale = .current) -> NumberEntry {
        NumberEntry(title: String(localized: "Weight"), actionTitle: String(localized: "Set weight"),
                    emptyTitle: String(localized: "Enter a weight"), identifier: "weight",
                    style: .decimal(maximumWholeDigits: 4, fractionDigits: 1), range: 0...9_999.9,
                    unitSymbol: unit.symbol, locale: locale)
    }

    static func distance(unit: WeightUnit, locale: Locale = .current) -> NumberEntry {
        NumberEntry(title: String(localized: "Distance"), actionTitle: String(localized: "Set distance"),
                    emptyTitle: String(localized: "Enter a distance"), identifier: "distance",
                    style: .decimal(maximumWholeDigits: 3, fractionDigits: 2), range: 0.01...999.99,
                    unitSymbol: unit.distanceSymbol, locale: locale)
    }

    static let reps = NumberEntry(
        title: String(localized: "Reps"), actionTitle: String(localized: "Set reps"),
        emptyTitle: String(localized: "Enter reps"), identifier: "reps",
        style: .whole(maximumDigits: 3), range: 1...999
    )

    static let sets = NumberEntry(
        title: String(localized: "Sets"), actionTitle: String(localized: "Set sets"),
        emptyTitle: String(localized: "Enter sets"), identifier: "sets",
        style: .whole(maximumDigits: 2), range: 1...Double(SetPlan.maxSets)
    )

    /// The top of a rep range ("8–12").
    static let repsUpTo = NumberEntry(
        title: String(localized: "Up to"), actionTitle: String(localized: "Set range"),
        emptyTitle: String(localized: "Enter reps"), identifier: "reps-up-to",
        style: .whole(maximumDigits: 3), range: 1...999
    )

    static let time = NumberEntry(
        title: String(localized: "Time"), actionTitle: String(localized: "Set time"),
        emptyTitle: String(localized: "Enter a time"), identifier: "time",
        style: .duration, range: 1...359_999
    )

    static let rest = NumberEntry(
        title: String(localized: "Rest"), actionTitle: String(localized: "Set rest"),
        emptyTitle: String(localized: "Enter a rest"), identifier: "rest",
        style: .duration,
        range: Double(SessionProgress.restRange.lowerBound)...Double(SessionProgress.restRange.upperBound)
    )

    // MARK: Text

    /// The value as the field starts out: "92.5", "1000" (never grouped), "1:30".
    func text(for value: Double) -> String {
        switch style {
        case .whole:
            return sanitized(String(Int(value.rounded())))
        case .decimal(_, let fractionDigits):
            return sanitized(value.formatted(.number.precision(.fractionLength(0...fractionDigits))
                .grouping(.never).locale(locale)))
        case .duration:
            let seconds = max(0, Int(value.rounded()))
            // 1:30:05 → 13005: the digits a person would type, with no leading zeros.
            let digits = seconds / 3600 * 10_000 + seconds % 3600 / 60 * 100 + seconds % 60
            return digits == 0 ? "" : sanitized(String(digits))
        }
    }

    /// The prompt shown in the empty field.
    var placeholder: String {
        switch style {
        case .whole, .decimal: "0"
        case .duration: "0:00"
        }
    }

    /// Keeps what the style allows. Any script's digits count, so a locale's own digits work.
    func sanitized(_ text: String) -> String {
        switch style {
        case .whole(let maximumDigits):
            return Self.trimmingLeadingZeros(String(Self.digits(in: text).prefix(maximumDigits)), keepingOne: true)
        case .decimal(let maximumWholeDigits, let fractionDigits):
            return sanitizedDecimal(text, maximumWholeDigits: maximumWholeDigits, fractionDigits: fractionDigits)
        case .duration:
            let typed = Self.digits(in: text)
            let digits = Self.trimmingLeadingZeros(typed, keepingOne: false)
            if digits.isEmpty, !typed.isEmpty {
                // A typed 0 reads 0:00 so zero can be entered; backspacing 0:05 to 0:0 still empties.
                return text.contains(":") && typed.count < 3 ? "" : Self.clock("0")
            }
            return Self.clock(String(digits.prefix(Self.maximumDurationDigits)))
        }
    }

    /// The typed number in display units (seconds for a duration), or nil while the field is empty.
    func value(from text: String) -> Double? {
        let clean = sanitized(text)
        switch style {
        case .whole:
            return Double(clean)
        case .decimal:
            let parts = clean.components(separatedBy: separator)
            guard let whole = parts.first, !whole.isEmpty else { return nil }
            let fraction = parts.count > 1 ? parts[1] : ""
            return Double(fraction.isEmpty ? whole : "\(whole).\(fraction)")
        case .duration:
            let digits = Self.digits(in: clean)
            guard !digits.isEmpty else { return nil }
            let seconds = Int(digits.suffix(2)) ?? 0
            let minutes = Int(digits.dropLast(2).suffix(2)) ?? 0
            let hours = Int(digits.dropLast(4)) ?? 0
            return Double(hours * 3600 + minutes * 60 + seconds)
        }
    }

    /// The button title when the typed number is outside `range`: "Between 0:15 and 10:00".
    var rangeMessage: String {
        String(localized: "Between \(display(range.lowerBound)) and \(display(range.upperBound))")
    }

    private func display(_ value: Double) -> String {
        switch style {
        case .duration: Format.stopwatch(seconds: Int(value))
        case .whole, .decimal: value.formatted(.number.locale(locale))
        }
    }

    // MARK: Helpers

    private func sanitizedDecimal(_ text: String, maximumWholeDigits: Int, fractionDigits: Int) -> String {
        var whole = ""
        var fraction = ""
        var hasSeparator = false
        for character in text {
            if let digit = character.wholeNumberValue {
                if hasSeparator {
                    if fraction.count < fractionDigits { fraction += String(digit) }
                } else if whole.count < maximumWholeDigits {
                    whole += String(digit)
                }
            } else if !hasSeparator, String(character) == separator || character == "." || character == "," {
                // Either "." or "," counts, so a pasted "92.5" works where the pad types "92,5".
                hasSeparator = true
            }
        }
        whole = Self.trimmingLeadingZeros(whole, keepingOne: true)
        if hasSeparator, whole.isEmpty { whole = "0" }
        return hasSeparator ? whole + separator + fraction : whole
    }

    private static func digits(in text: String) -> String {
        text.compactMap(\.wholeNumberValue).map(String.init).joined()
    }

    private static func trimmingLeadingZeros(_ digits: String, keepingOne: Bool) -> String {
        let trimmed = String(digits.drop { $0 == "0" })
        return trimmed.isEmpty && keepingOne && !digits.isEmpty ? "0" : trimmed
    }

    /// "5" → "0:05", "130" → "1:30", "13005" → "1:30:05". An input mask, not a formatted duration:
    /// seconds above 59 stay as typed until read, like a timer's keypad.
    private static func clock(_ digits: String) -> String {
        guard !digits.isEmpty else { return "" }
        let padded = String(repeating: "0", count: max(0, 3 - digits.count)) + digits
        let seconds = padded.suffix(2)
        let rest = padded.dropLast(2)
        guard rest.count > 2 else { return "\(rest):\(seconds)" }
        return "\(rest.dropLast(2)):\(rest.suffix(2)):\(seconds)"
    }
}

// MARK: - Sheet

/// Typing a number instead of stepping to it, for a big change (warm-up to working sets, a 45-minute
/// cardio target). Opened by tapping the value between − and +. Uses the system number pad: large
/// keys, the locale's separator, and VoiceOver support for free.
struct NumberEntrySheet: View {
    let entry: NumberEntry
    /// What the number belongs to, shown above the field: the exercise, or "Exercise · Set 2".
    let eyebrow: String
    let value: Double
    let onSet: (Double) -> Void
    let onCancel: () -> Void

    @State private var text = ""
    @State private var selection: TextSelection?
    @FocusState private var isFocused: Bool

    private var typed: Double? { entry.value(from: text) }
    private var isValid: Bool { typed.map(entry.range.contains) ?? false }
    private var buttonTitle: String {
        guard typed != nil else { return entry.emptyTitle }
        return isValid ? entry.actionTitle : entry.rangeMessage
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(entry.title).sbText(.title).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(String(localized: "Cancel"), action: onCancel)
                    .buttonStyle(SBTextButtonStyle(color: SBColor.textMuted))
            }

            Text(eyebrow).sbText(.eyebrow)
                .padding(.top, SBSpace.s16)

            field
                .padding(.top, SBSpace.s10)

            Button(buttonTitle, action: save)
                .buttonStyle(.sbPrimary(.large))
                .disabled(!isValid)
                .padding(.top, SBSpace.s16)
        }
        .onAppear {
            text = entry.text(for: value)
            isFocused = true
        }
        .onChange(of: isFocused) { _, focused in
            // Selected once the field has focus (earlier is ignored), so the first key replaces the
            // old number instead of appending to it.
            if focused { selection = TextSelection(range: text.startIndex..<text.endIndex) }
        }
        .onChange(of: text) { _, newText in
            let clean = entry.sanitized(newText)
            guard clean != newText else { return }
            text = clean
            // A rewrite (a time's colon moving) keeps typing at the end.
            selection = TextSelection(insertionPoint: clean.endIndex)
        }
    }

    private var field: some View {
        HStack(alignment: .firstTextBaseline, spacing: SBSpace.s8) {
            TextField("", text: $text, selection: $selection,
                      prompt: Text(verbatim: entry.placeholder).foregroundStyle(SBColor.textMuted))
                .sbText(.display)
                .monospacedDigit()
                .keyboardType(keyboard)
                .focused($isFocused)
                .tint(SBColor.accent)
                .accessibilityLabel(accessibilityLabel)
                .accessibilityValue(accessibilityValue)
                .accessibilityIdentifier("\(entry.identifier)-entry")
            if let unitSymbol = entry.unitSymbol {
                Text(unitSymbol).sbText(.number, color: SBColor.textMuted)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, SBLayout.fieldPadding)
        .padding(.vertical, SBSpace.s16)
        .background(SBColor.bg, in: RoundedRectangle(cornerRadius: SBRadius.box))
        .overlay {
            RoundedRectangle(cornerRadius: SBRadius.box).strokeBorder(SBColor.line, lineWidth: SBStroke.hairline)
        }
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
    }

    private var keyboard: UIKeyboardType {
        if case .decimal = entry.style { .decimalPad } else { .numberPad }
    }

    private var accessibilityLabel: String {
        entry.unitSymbol.map { String(localized: "\(entry.title) (\($0))") } ?? entry.title
    }

    /// A time reads as "1 minute, 30 seconds" rather than "1 colon 30".
    private var accessibilityValue: String {
        guard entry.style == .duration, let typed else { return text }
        return Format.spokenDuration(seconds: Int(typed))
    }

    private func save() {
        guard let typed, isValid else { return }
        onSet(typed)
    }
}

#if DEBUG
private struct NumberEntryPreview: View {
    let entry: NumberEntry
    let value: Double
    @State private var isPresented = true

    var body: some View {
        SBColor.bg.ignoresSafeArea()
            .sbSheet(isPresented: $isPresented) {
                NumberEntrySheet(entry: entry, eyebrow: "Back Squat", value: value,
                                 onSet: { _ in isPresented = false }, onCancel: { isPresented = false })
            }
            .preferredColorScheme(.dark)
    }
}

#Preview("Weight") {
    NumberEntryPreview(entry: .weight(unit: .kilograms), value: 92.5)
}

#Preview("Time") {
    NumberEntryPreview(entry: .time, value: 1_800)
}

#Preview("Empty") {
    NumberEntryPreview(entry: .rest, value: 0)
}

#Preview("Largest text") {
    NumberEntryPreview(entry: .weight(unit: .kilograms), value: 92.5).dynamicTypeSize(.accessibility5)
}
#endif
