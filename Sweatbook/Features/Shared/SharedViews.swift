import SwiftUI
import UIKit

// MARK: - Avatar

/// Profile photo in a circle, or the name's first letter on `surfaceDeep` with a tobacco ring
/// (DESIGN.md §13).
struct ProfileAvatar: View {
    let name: String
    let photoData: Data?
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(SBColor.surfaceDeep)
            if let image = photoData.flatMap(UIImage.init(data:)) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .clipShape(Circle())
            } else {
                Text(initial).sbText(size >= SBSize.Circle.avatarLarge ? .display : .itemTitle)
            }
        }
        .frame(width: size, height: size)
        .overlay { Circle().strokeBorder(SBColor.accent, lineWidth: SBStroke.hairline) }
        .accessibilityHidden(true)
    }

    private var initial: String {
        name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? ""
    }
}

// MARK: - Radio list sheet

/// One choice in a `RadioListSheet`.
struct RadioOption<Value: Hashable>: Identifiable {
    let value: Value
    let title: String
    var note: String?
    var section: String?

    var id: Value { value }
}

/// Bottom sheet with a radio list (DESIGN.md §6: more than ~4 options open a sheet list).
/// Picking an option selects it, then the sheet closes itself after `SBMotion.selectionPause`;
/// `onPick` only applies the choice.
struct RadioListSheet<Value: Hashable>: View {
    let title: String
    var subtitle: String?
    let options: [RadioOption<Value>]
    let selection: Value?
    let onPick: (Value) -> Void
    let onDone: () -> Void

    @Environment(\.sbDismissSheet) private var dismissSheet

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SBSheetHeader(title: title, subtitle: subtitle, actionTitle: String(localized: "Done"), action: onDone)
            OptionRows(options: options, isSelected: { $0 == selection }) { value in
                onPick(value)
                dismissSheet.afterSelection()
            }
        }
    }
}

/// Bottom sheet with short options as wrapping chips under their section labels, for long lists
/// of one- or two-word names (muscle groups) that would scroll for several screens as rows.
/// Picking a chip selects it, then the sheet closes itself like `RadioListSheet`.
struct ChipListSheet<Value: Hashable>: View {
    let title: String
    var subtitle: String?
    let options: [RadioOption<Value>]
    let selection: Value?
    let onPick: (Value) -> Void
    let onDone: () -> Void

    @Environment(\.sbDismissSheet) private var dismissSheet

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SBSheetHeader(title: title, subtitle: subtitle, actionTitle: String(localized: "Done"), action: onDone)
            ChipSections(options: options, isSelected: { $0 == selection }) { value in
                onPick(value)
                dismissSheet.afterSelection()
            }
        }
    }
}

/// Bottom sheet like `ChipListSheet` where any number of chips can be on. Tapping a chip
/// toggles it and keeps the sheet open; Done closes it.
struct MultiSelectChipSheet<Value: Hashable>: View {
    let title: String
    var subtitle: String?
    let options: [RadioOption<Value>]
    let isSelected: (Value) -> Bool
    let onToggle: (Value) -> Void
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SBSheetHeader(title: title, subtitle: subtitle, actionTitle: String(localized: "Done"), action: onDone)
            ChipSections(options: options, isSelected: isSelected, onTap: onToggle)
        }
    }
}

/// Wrapping chips under their section labels, shared by the single- and multi-select chip sheets.
private struct ChipSections<Value: Hashable>: View {
    let options: [RadioOption<Value>]
    let isSelected: (Value) -> Bool
    let onTap: (Value) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: SBSpace.s20) {
            ForEach(sections, id: \.title) { section in
                VStack(alignment: .leading, spacing: SBSpace.s8) {
                    if let title = section.title {
                        Text(title).sbText(.eyebrow)
                            .accessibilityAddTraits(.isHeader)
                    }
                    SBChipGroup {
                        ForEach(section.options) { option in
                            SBChip(option.title, isSelected: isSelected(option.value)) {
                                onTap(option.value)
                            }
                        }
                    }
                }
                .padding(.bottom, SBSpace.s20)
                .sbRuleBelow()
            }
        }
        .padding(.top, SBSpace.s8)
    }

    /// Consecutive options with the same section, in the order given.
    private var sections: [(title: String?, options: [RadioOption<Value>])] {
        options.reduce(into: []) { sections, option in
            if let last = sections.indices.last, sections[last].title == option.section {
                sections[last].options.append(option)
            } else {
                sections.append((option.section, [option]))
            }
        }
    }
}

/// The sectioned rows of a `RadioListSheet`.
private struct OptionRows<Value: Hashable>: View {
    let options: [RadioOption<Value>]
    let isSelected: (Value) -> Bool
    let onTap: (Value) -> Void

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                if let section = option.section, index == 0 || options[index - 1].section != section {
                    Text(section).sbText(.eyebrow)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, index == 0 ? 0 : SBSpace.s20)
                        .padding(.bottom, SBSpace.s8)
                }
                SBRadioRow(option.title, isSelected: isSelected(option.value), note: option.note) {
                    onTap(option.value)
                }
                .sbRuleAbove(when: index == 0 || option.section != options[index - 1].section)
            }
        }
        .padding(.top, SBSpace.s8)
    }
}

extension View {
    /// Rule above only when `condition` holds (the first row of a list or section).
    @ViewBuilder func sbRuleAbove(when condition: Bool) -> some View {
        if condition { sbRuleAbove() } else { self }
    }
}

// MARK: - Search field

/// Outlined search field above a list, with a clear button once there's text.
struct SearchField: View {
    let prompt: String
    @Binding var text: String

    init(_ prompt: String, text: Binding<String>) {
        self.prompt = prompt
        self._text = text
    }

    var body: some View {
        HStack(spacing: SBLayout.iconGap) {
            SBIconView(.search, size: SBSize.Icon.m, color: SBColor.textMuted)
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(SBColor.textMuted))
                .sbText(.body)
                .tint(SBColor.accent)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .accessibilityLabel(prompt)
            if !text.isEmpty {
                SBIconButton(.close, label: String(localized: "Clear search"), color: SBColor.textMuted) { text = "" }
            }
        }
        .padding(.horizontal, SBLayout.fieldPadding)
        .frame(minHeight: SBSize.Control.row)
        .overlay {
            RoundedRectangle(cornerRadius: SBRadius.box).strokeBorder(SBColor.line, lineWidth: SBStroke.hairline)
        }
    }
}

// MARK: - Dictation unavailable

/// Why dictation can't run, under the field it belongs to. A refused microphone gets a way to
/// Settings, since nothing in the app can ask again.
struct DictationUnavailableNote: View {
    let state: Dictation.State
    @Environment(\.openURL) private var openURL

    var body: some View {
        switch state {
        case .microphoneDenied:
            VStack(alignment: .leading, spacing: 0) {
                Text("Allow microphone access in Settings to dictate.").sbText(.bodySmall)
                Button(String(localized: "Open Settings")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(.sbText)
            }
        case .unavailable(let reason):
            Text(reason).sbText(.bodySmall)
        case .idle, .preparing, .listening:
            EmptyView()
        }
    }
}

// MARK: - Empty state

/// What a screen or section shows before there is anything in it: a mono label, one line of
/// explanation and, when there is an obvious next step, a button for it.
struct EmptyStateView: View {
    let label: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: SBLayout.labelGapLarge) {
            Text(label).sbText(.eyebrow)
            Text(message).sbText(.body, color: SBColor.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.sbDashed)
                    .padding(.top, SBSpace.s4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Durations

enum RestOptions {
    /// Rest choices offered everywhere a rest time is picked.
    /// Zero means no rest timer starts after a set.
    static let seconds = [0, 30, 45, 60, 75, 90, 120, 150, 180, 240, 300]

    static var radioOptions: [RadioOption<Int>] {
        seconds.map { RadioOption(value: $0, title: Format.rest(seconds: $0)) }
    }
}

#if DEBUG
#Preview("Chip list sheet") {
    ChipListSheet(
        title: "Muscle group",
        options: [
            RadioOption(value: "chest", title: "Chest", section: "Upper body"),
            RadioOption(value: "lats", title: "Lats", section: "Upper body"),
            RadioOption(value: "side-delts", title: "Side delts", section: "Upper body"),
            RadioOption(value: "quads", title: "Quads", section: "Lower body"),
            RadioOption(value: "glutes", title: "Glutes", section: "Lower body"),
        ],
        selection: "lats",
        onPick: { _ in },
        onDone: {}
    )
    .padding(SBLayout.sideMargin)
    .background(SBColor.bg)
}

#Preview("Chip list sheet, largest text") {
    ChipListSheet(
        title: "Muscle group",
        options: [
            RadioOption(value: "chest", title: "Chest", section: "Upper body"),
            RadioOption(value: "side-delts", title: "Side delts", section: "Upper body"),
            RadioOption(value: "hamstrings", title: "Hamstrings", section: "Lower body"),
        ],
        selection: nil,
        onPick: { _ in },
        onDone: {}
    )
    .padding(SBLayout.sideMargin)
    .background(SBColor.bg)
    .dynamicTypeSize(.accessibility5)
}

#Preview("Multi-select chip sheet") {
    let selected: Set<String> = ["chest", "glutes"]
    MultiSelectChipSheet(
        title: "Muscle group",
        subtitle: "Choose one or more",
        options: [
            RadioOption(value: "all", title: "All"),
            RadioOption(value: "chest", title: "Chest", section: "Upper body"),
            RadioOption(value: "lats", title: "Lats", section: "Upper body"),
            RadioOption(value: "side-delts", title: "Side delts", section: "Upper body"),
            RadioOption(value: "quads", title: "Quads", section: "Lower body"),
            RadioOption(value: "glutes", title: "Glutes", section: "Lower body"),
        ],
        isSelected: selected.contains,
        onToggle: { _ in },
        onDone: {}
    )
    .padding(SBLayout.sideMargin)
    .background(SBColor.bg)
}
#endif
