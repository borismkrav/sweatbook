import SwiftUI

// MARK: - Chip

/// Selectable chip — DESIGN.md §6. Selected: tobacco fill + `onAccent`. Unselected: bare `textMuted` label, no outline.
/// More than ~4 options → use a bottom sheet list instead. Never a horizontally scrolling row.
struct SBChip: View {
    enum Kind {
        /// 36pt, mono label (type filters). May carry a workout-type mark.
        case filter
        /// 36pt, sans label (Coach suggestions).
        case suggestion
        /// 44pt, sans label (Fine-tune options).
        case option
    }

    let title: String
    let isSelected: Bool
    var kind: Kind = .option
    var mark: SBWorkoutKind?
    let action: () -> Void

    init(_ title: String, isSelected: Bool, kind: Kind = .option, mark: SBWorkoutKind? = nil, action: @escaping () -> Void) {
        self.title = title
        self.isSelected = isSelected
        self.kind = kind
        self.mark = mark
        self.action = action
    }

    private var style: SBTextStyle {
        switch kind {
        case .filter: .buttonSmall
        case .suggestion: .bodySmall
        case .option: .body
        }
    }

    /// Counts taps so the selection haptic answers the finger, not programmatic changes.
    @State private var taps = 0

    private var height: CGFloat { kind == .option ? SBSize.Control.option : SBSize.Control.chip }
    private var padding: CGFloat { kind == .option ? SBLayout.chipPadding : SBLayout.chipPaddingCompact }

    var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            HStack(spacing: SBLayout.iconGapCompact) {
                if let mark {
                    SBTypeMark(kind: mark, size: SBSize.Mark.xs, color: isSelected ? SBColor.onAccent : nil)
                }
                Text(title).sbText(style, color: isSelected ? SBColor.onAccent : SBColor.textMuted)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, padding)
            .frame(minHeight: height)
            .background {
                RoundedRectangle(cornerRadius: SBRadius.box).fill(isSelected ? SBColor.accent : .clear)
            }
            .animation(SBMotion.standard, value: isSelected)
            .frame(minHeight: SBSize.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle(scales: true))
        // Suggestion chips send a prompt rather than select something.
        .sensoryFeedback(.selection, trigger: taps) { _, _ in kind != .suggestion }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Wrapping row of chips with the token gap.
struct SBChipGroup<Content: View>: View {
    var spacing: CGFloat = SBLayout.chipGap
    @ViewBuilder let content: Content

    var body: some View {
        SBFlowLayout(spacing: spacing) { content }
    }
}

/// Left-aligned wrapping layout.
struct SBFlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].indices.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows
    }
}

// MARK: - Text field

/// Bordered text field — DESIGN.md §6. Optional trailing accessory (dictation, send).
struct SBTextField<Accessory: View>: View {
    enum Size { case regular, compact }

    let placeholder: String
    @Binding var text: String
    var size: Size = .regular
    /// `bg` fill when the field sits on a `surface` (card, sheet); transparent on `bg`.
    var filled = false
    @ViewBuilder var accessory: Accessory

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 0) {
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(SBColor.textMuted))
                .sbText(size == .regular ? .bodyLarge : .body, color: isEnabled ? SBColor.text : SBColor.textMuted)
                .tint(SBColor.accent)
            accessory
        }
        .padding(.leading, SBLayout.fieldPadding)
        .padding(.trailing, Accessory.self == EmptyView.self ? SBLayout.fieldPadding : SBSpace.s4)
        .frame(minHeight: size == .regular ? SBSize.Control.field : SBSize.Control.fieldCompact)
        .background {
            RoundedRectangle(cornerRadius: SBRadius.box).fill(!isEnabled ? SBColor.surface : filled ? SBColor.bg : .clear)
        }
        .overlay {
            RoundedRectangle(cornerRadius: SBRadius.box).strokeBorder(SBColor.line, lineWidth: SBStroke.hairline)
        }
    }
}

extension SBTextField where Accessory == EmptyView {
    init(_ placeholder: String, text: Binding<String>, size: Size = .regular, filled: Bool = false) {
        self.init(placeholder: placeholder, text: text, size: size, filled: filled) { EmptyView() }
    }
}

/// Multi-line text box with optional dictation and submit buttons at its lower right.
struct SBTextArea: View {
    enum Size { case regular, compact }

    /// A prompt box's submit arrow, to the right of dictation.
    struct Submit {
        let label: String
        var isEnabled = true
        var isWorking = false
        let action: () -> Void
    }

    let placeholder: String
    @Binding var text: String
    var size: Size = .regular
    var isListening = false
    /// Declared before `onDictate` so dictation can still be the trailing closure.
    var submit: Submit?
    var onDictate: (() -> Void)?

    private var buttonCount: CGFloat { (onDictate == nil ? 0 : 1) + (submit == nil ? 0 : 1) }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(SBColor.textMuted), axis: .vertical)
                .sbText(.body)
                .tint(SBColor.accent)
                .padding(SBSpace.s14)
                .padding(.trailing, SBSize.touchTarget * buttonCount)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            HStack(spacing: 0) {
                if let onDictate {
                    SBDictationButton(isListening: isListening, action: onDictate)
                }
                if let submit {
                    SBSubmitButton(label: submit.label, isWorking: submit.isWorking, action: submit.action)
                        .disabled(!submit.isEnabled)
                }
            }
            .padding(SBSpace.s4)
        }
        .frame(minHeight: size == .regular ? SBSize.Control.textArea : SBSize.Control.textAreaCompact)
        .overlay {
            RoundedRectangle(cornerRadius: SBRadius.box).strokeBorder(SBColor.line, lineWidth: SBStroke.hairline)
        }
    }
}

/// Dictation button in a 44pt target. Fills a tobacco circle while listening.
struct SBDictationButton: View {
    enum Style {
        /// 30pt outlined circle with a small mic (text boxes, e.g. Profile goals).
        case circle
        /// Bare mic glyph inside a field (e.g. Ask Coach prompt).
        case glyph
    }

    var style: Style = .circle
    /// Mic color at rest for `.glyph` (tobacco by default, muted inside a filled field).
    var color: Color = SBColor.accent
    var isListening = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if style == .circle || isListening {
                    Circle()
                        .fill(isListening ? SBColor.accent : .clear)
                        .overlay {
                            Circle().strokeBorder(isListening ? SBColor.accent : SBColor.line, lineWidth: SBStroke.hairline)
                        }
                        .frame(width: SBSize.Circle.dictation, height: SBSize.Circle.dictation)
                }
                if style == .glyph && !isListening {
                    SBIconView(.dictation, color: color)
                } else {
                    SBIconView(.dictation, size: SBSize.Icon.m, color: isListening ? SBColor.onAccent : SBColor.text)
                }
            }
            .frame(width: SBSize.touchTarget, height: SBSize.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle())
        .accessibilityLabel(isListening ? "Stop dictation" : "Dictate")
    }
}

/// Up-arrow submit for a prompt box, in a 44pt target beside dictation. Fills tobacco once
/// there is something to send; outlined while disabled, with a spinner while the request runs.
struct SBSubmitButton: View {
    let label: String
    var isWorking = false
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(isEnabled ? SBColor.accent : .clear)
                    .overlay {
                        Circle().strokeBorder(isEnabled ? SBColor.accent : SBColor.line, lineWidth: SBStroke.hairline)
                    }
                    .frame(width: SBSize.Circle.dictation, height: SBSize.Circle.dictation)
                if isWorking {
                    ProgressView()
                        .controlSize(.small)
                        .tint(SBColor.textMuted)
                } else {
                    SBIconView(.submit, color: isEnabled ? SBColor.onAccent : SBColor.textMuted)
                }
            }
            .frame(width: SBSize.touchTarget, height: SBSize.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle())
        .accessibilityLabel(label)
    }
}

// MARK: - Switch

/// 52×30 pill. On: tobacco track. Off: outline track.
struct SBToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: SBSpace.s12) {
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule()
                        .fill(configuration.isOn ? SBColor.accent : .clear)
                        .overlay { Capsule().strokeBorder(configuration.isOn ? SBColor.accent : SBColor.line, lineWidth: SBStroke.hairline) }
                    Circle()
                        .fill(configuration.isOn ? SBColor.onAccent : SBColor.textMuted)
                        .frame(width: SBSize.Switch.knob, height: SBSize.Switch.knob)
                        .padding(.horizontal, (SBSize.Switch.height - SBSize.Switch.knob) / 2)
                }
                .frame(width: SBSize.Switch.width, height: SBSize.Switch.height)
                .animation(SBMotion.standard, value: configuration.isOn)
            }
            .frame(minHeight: SBSize.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}

extension ToggleStyle where Self == SBToggleStyle {
    static var sb: SBToggleStyle { SBToggleStyle() }
}

// MARK: - Segmented control

/// Up to 4 equal segments. More options → bottom sheet list.
struct SBSegmented<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    /// Equal segments across the width; `false` sizes each segment to its label, for a control
    /// sitting at the end of a settings row.
    var fillsWidth = true

    /// Counts taps so the selection haptic answers the finger, not programmatic changes.
    @State private var taps = 0

    var body: some View {
        HStack(spacing: SBSpace.s6) {
            ForEach(options, id: \.value) { option in
                let isOn = option.value == selection
                Button {
                    taps += 1
                    selection = option.value
                } label: {
                    Text(option.title)
                        .sbText(.buttonSmall, color: isOn ? SBColor.onAccent : SBColor.textMuted)
                        .padding(.horizontal, fillsWidth ? 0 : SBLayout.chipPaddingCompact)
                        .frame(maxWidth: fillsWidth ? .infinity : nil)
                        .frame(minHeight: SBSize.Control.option)
                        .background { RoundedRectangle(cornerRadius: SBRadius.box).fill(isOn ? SBColor.accent : .clear) }
                        .animation(SBMotion.standard, value: isOn)
                        .frame(minHeight: SBSize.touchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SBPressStyle(scales: true))
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: taps)
    }
}

// MARK: - Stepper

/// Settings-style row with − value + controls, each in a 44pt target. The value is announced
/// as one adjustable element for VoiceOver.
struct SBStepperRow: View {
    let title: String
    let value: String
    let decrement: () -> Void
    let increment: () -> Void
    /// Typing the value instead of stepping to it, for a big change. Tapping the value calls it.
    var edit: (() -> Void)?

    var body: some View {
        SBRow(size: .large) {
            Text(title).sbText(.bodyLarge)
        } trailing: {
            HStack(spacing: 0) {
                SBIconButton(.remove, label: String(localized: "Decrease \(title)"), action: decrement)
                if let edit {
                    Button(action: edit) {
                        valueText.frame(minHeight: SBSize.Control.rowLarge).contentShape(Rectangle())
                    }
                    .buttonStyle(SBPressStyle(scales: true))
                } else {
                    valueText
                }
                SBIconButton(.add, label: String(localized: "Increase \(title)"), action: increment)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(value)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: increment()
                case .decrement: decrement()
                @unknown default: break
                }
            }
            .accessibilityActions {
                if let edit { Button(String(localized: "Type \(title.lowercased())"), action: edit) }
            }
        }
    }

    private var valueText: some View {
        Text(value).sbText(.number).monospacedDigit()
            .frame(minWidth: SBSize.Control.rowLarge)
    }
}
