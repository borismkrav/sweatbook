import SwiftUI

// MARK: - Screen

/// Screen container: `bg` everywhere, 24pt side margins, content from the safe-area top,
/// scroll without visible indicators (DESIGN.md §4).
struct SBScreen<Header: View, Content: View>: View {
    var scrolls = true
    @ViewBuilder var header: Header
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            header
                .frame(minHeight: SBLayout.headerHeight)
                .padding(.horizontal, SBLayout.sideMargin)
            if scrolls {
                ScrollView {
                    content
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, SBLayout.sideMargin)
                        .padding(.bottom, SBLayout.sectionGap)
                }
                .scrollIndicators(.hidden)
                // Dragging the content dismisses the keyboard, so a focused field is never a dead end.
                .scrollDismissesKeyboard(.interactively)
                // Rows can have swipe actions, as they would in a List.
                .swipeActionsContainer()
            } else {
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.horizontal, SBLayout.sideMargin)
            }
        }
        .background(SBColor.bg.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: - Header

/// 44pt header row: optional leading button · centered or leading wordmark · optional trailing button.
struct SBHeader<Leading: View, Trailing: View>: View {
    let title: String
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        ZStack {
            if Leading.self == EmptyView.self {
                Text(title).sbText(.wordmark).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(title).sbText(.wordmark)
            }
            HStack(spacing: 0) {
                leading
                Spacer(minLength: 0)
                trailing
            }
        }
        .frame(minHeight: SBLayout.headerHeight)
        .accessibilityElement(children: .contain)
    }
}

extension SBHeader where Leading == EmptyView, Trailing == EmptyView {
    /// Tab root: wordmark on the left.
    init(_ title: String) {
        self.init(title: title, leading: { EmptyView() }, trailing: { EmptyView() })
    }
}

extension SBHeader where Trailing == EmptyView {
    init(_ title: String, @ViewBuilder leading: () -> Leading) {
        self.init(title: title, leading: leading, trailing: { EmptyView() })
    }
}

/// Back button for headers. Always pops to the previous screen (DESIGN.md §8).
struct SBBackButton: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SBIconButton(.back, label: "Back", alignment: .leading) { dismiss() }
    }
}

// MARK: - Surfaces

/// `surface` box with 2pt corners.
struct SBCard<Content: View>: View {
    var padding: CGFloat = SBLayout.cardPadding
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background(SBColor.surface, in: RoundedRectangle(cornerRadius: SBRadius.box))
    }
}

/// 1pt `line` divider.
struct SBDivider: View {
    var body: some View {
        Rectangle().fill(SBColor.line).frame(height: SBStroke.hairline)
    }
}

/// Lists carry one rule, under their heading; rows are separated by space, never by lines
/// (DESIGN.md §4), so the screen stays calm and the heading reads as the section's edge.
extension View {
    /// 1pt `line` rule under the view: a heading with its list directly below (folder headers, group labels).
    func sbRuleBelow() -> some View {
        overlay(alignment: .bottom) { SBDivider() }
    }

    /// 1pt `line` rule above the view: a list's container, placed under its heading.
    func sbRuleAbove() -> some View {
        overlay(alignment: .top) { SBDivider() }
    }
}

// MARK: - Sections

/// Grouped section, as in iOS Settings: a mono label, then the rows together on one `surface`
/// group with a hairline between them, then an optional footnote. The label and footnote sit
/// flush with the group's edge, in line with screen titles and field labels. Screens stack sections with
/// `SBLayout.sectionGapLarge`, so the label sits close to its own rows and far from the group above.
struct SBSection<Rows: View, Footer: View>: View {
    var title: String?
    var icon: SBIcon?
    /// Short metadata at the end of the label line (a count, a date range, a unit).
    var detail: String?
    /// Off for content that fills the group edge to edge and pads itself (e.g. a row of stat cells).
    var insetsRows = true
    @ViewBuilder var rows: Rows
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                HStack(spacing: SBLayout.iconGap) {
                    SBEyebrow(title, icon: icon).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    if let detail { Text(detail).sbText(.meta) }
                }
                .padding(.bottom, SBLayout.labelGap)
            }
            VStack(spacing: 0) {
                Group(subviews: rows) { subviews in
                    ForEach(subviews) { subview in
                        subview.padding(.horizontal, insetsRows ? SBLayout.groupPadding : 0)
                        if subview.id != subviews.last?.id {
                            SBDivider().padding(.leading, SBLayout.groupPadding)
                        }
                    }
                }
            }
            .background(SBColor.surface, in: RoundedRectangle(cornerRadius: SBRadius.box))
            footer
                .padding(.top, SBLayout.labelGap)
        }
    }
}

extension SBSection where Footer == EmptyView {
    init(title: String? = nil, icon: SBIcon? = nil, detail: String? = nil, insetsRows: Bool = true,
         @ViewBuilder rows: () -> Rows) {
        self.init(title: title, icon: icon, detail: detail, insetsRows: insetsRows, rows: rows, footer: { EmptyView() })
    }
}

// MARK: - Labels

/// Mono eyebrow label, optionally led by an icon or workout mark.
struct SBEyebrow: View {
    let text: String
    var icon: SBIcon?
    var iconVariant: SBIcon.Variant = .outline
    var mark: SBWorkoutKind?
    var strong = false

    init(_ text: String, icon: SBIcon? = nil, iconVariant: SBIcon.Variant = .outline,
         mark: SBWorkoutKind? = nil, strong: Bool = false) {
        self.text = text
        self.icon = icon
        self.iconVariant = iconVariant
        self.mark = mark
        self.strong = strong
    }

    var body: some View {
        HStack(spacing: SBSpace.s10) {
            if let icon {
                SBIconView(icon, variant: iconVariant, size: SBSize.Icon.m, color: SBColor.accent)
            }
            if let mark {
                SBTypeMark(kind: mark, size: SBSize.Mark.s)
            }
            Text(text).sbText(strong ? .eyebrowStrong : .eyebrow)
        }
    }
}

/// "ASK COACH"-style label: Coach mark + mono label (DESIGN.md §9).
struct SBCoachLabel: View {
    let text: String
    var strong = false

    init(_ text: String, strong: Bool = false) {
        self.text = text
        self.strong = strong
    }

    var body: some View {
        SBEyebrow(text, icon: .coach, iconVariant: .mark, strong: strong)
    }
}

// MARK: - Rows

/// Row height roles.
enum SBRowSize {
    case compact, regular, tall, large, xLarge

    var height: CGFloat {
        switch self {
        case .compact: SBSize.Control.rowCompact
        case .regular: SBSize.Control.row
        case .tall: SBSize.Control.rowTall
        case .large: SBSize.Control.rowLarge
        case .xLarge: SBSize.Control.rowXLarge
        }
    }
}

/// Generic list row: leading content, flexible middle, trailing content. No rule of its own;
/// the list's heading carries the only line.
struct SBRow<Leading: View, Trailing: View>: View {
    var size: SBRowSize = .regular
    var spacing: CGFloat = SBLayout.iconGap
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: spacing) {
            leading
            Spacer(minLength: 0)
            trailing
        }
        .frame(minHeight: size.height)
    }
}

/// Title + value row (e.g. "Hip Thrust … 3 × 10", "Units … KG").
struct SBValueRow: View {
    let title: String
    let value: String
    var size: SBRowSize = .regular
    var titleStyle: SBTextStyle = .body

    var body: some View {
        SBRow(size: size) {
            Text(title).sbText(titleStyle)
        } trailing: {
            Text(value).sbText(.value)
        }
    }
}

/// Tappable row that opens a sheet or pushes a screen: optional icon, title, summary, chevron.
struct SBDisclosureRow: View {
    let title: String
    var icon: SBIcon?
    var summary: String?
    /// Shows the summary as the row's current value (tobacco mono, e.g. "02:00", "SONNET 5.5")
    /// instead of muted metadata (e.g. a count). Pass it in the case it should show.
    var summaryIsValue = false
    var opensSheet = false
    var muted = false
    /// `.bodyLarge` for settings-style rows; `.body` for a secondary row under a field (e.g. Fine-tune).
    var titleStyle: SBTextStyle = .bodyLarge
    let action: () -> Void

    init(_ title: String, icon: SBIcon? = nil, summary: String? = nil, summaryIsValue: Bool = false,
         opensSheet: Bool = false, muted: Bool = false, titleStyle: SBTextStyle = .bodyLarge,
         action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.summary = summary
        self.summaryIsValue = summaryIsValue
        self.opensSheet = opensSheet
        self.muted = muted
        self.titleStyle = titleStyle
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            SBRow(size: .regular) {
                if let icon { SBIconView(icon, size: SBSize.Icon.m, color: SBColor.accent) }
                Text(title).sbText(titleStyle, color: muted ? SBColor.textMuted : SBColor.text)
            } trailing: {
                if let summary {
                    if summaryIsValue {
                        Text(summary).sbText(.value, color: SBColor.accent)
                    } else {
                        Text(summary).sbText(.meta)
                    }
                }
                SBIconView(opensSheet ? .chevronDown : .chevronRight, color: SBColor.textMuted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle())
    }
}

/// Radio row for sheet lists: optional leading icon, title, optional mono note under it,
/// tobacco check on the selected row.
struct SBRadioRow: View {
    let title: String
    let isSelected: Bool
    var note: String?
    /// A third line under the note, for a fact that reads on its own (a workout's folder).
    var detail: String?
    var icon: SBIcon?
    /// Keep the icon column empty so the title aligns with sibling rows that have icons.
    var reservesIconSpace = false
    let action: () -> Void

    init(_ title: String, isSelected: Bool, note: String? = nil, detail: String? = nil, icon: SBIcon? = nil,
         reservesIconSpace: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.isSelected = isSelected
        self.note = note
        self.detail = detail
        self.icon = icon
        self.reservesIconSpace = reservesIconSpace
        self.action = action
    }

    /// Counts taps so the selection haptic answers the finger, not programmatic changes.
    @State private var taps = 0

    var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            SBRow(size: note == nil ? .tall : .xLarge) {
                if let icon {
                    SBIconView(icon, color: SBColor.accent).frame(width: SBSize.Icon.xl)
                } else if reservesIconSpace {
                    Color.clear.frame(width: SBSize.Icon.xl, height: SBSize.Icon.xl)
                }
                VStack(alignment: .leading, spacing: SBSpace.s4) {
                    Text(title).sbText(note == nil ? .bodyLarge : (isSelected ? .itemTitleStrong : .itemTitle),
                                       color: note == nil || isSelected ? SBColor.text : SBColor.textMuted)
                    if let note { Text(note).sbText(.meta) }
                    if let detail { Text(detail).sbText(.meta) }
                }
                .padding(.vertical, detail == nil ? 0 : SBSpace.s8)
            } trailing: {
                if isSelected { SBIconView(.done, color: SBColor.accent) }
            }
            .animation(SBMotion.standard, value: isSelected)
            .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle())
        .sensoryFeedback(.selection, trigger: taps)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}

/// Collapsible folder header — DESIGN.md §11. Sits above its folder's `SBSection` group as that
/// section's label, the way iOS draws a collapsible list section header: flush with the group edge,
/// `labelGap` above the rows. The slack that makes up the 44pt target sits above the label, so the
/// label stays attached to its rows and the whole strip stays tappable.
///
/// Folders that can be edited pass menu items as `actions`; they open from a Row actions button at
/// the end of the strip, so rename and delete are visible rather than hidden behind a long press.
struct SBFolderHeader<Actions: View>: View {
    let name: String
    let count: Int
    var isFolder = true
    @Binding var isOpen: Bool
    @ViewBuilder let actions: () -> Actions

    init(name: String, count: Int, isFolder: Bool = true, isOpen: Binding<Bool>,
         @ViewBuilder actions: @escaping () -> Actions) {
        self.name = name
        self.count = count
        self.isFolder = isFolder
        self._isOpen = isOpen
        self.actions = actions
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            toggle
            if Actions.self != EmptyView.self { actionsMenu }
        }
    }

    private var toggle: some View {
        Button { isOpen.toggle() } label: {
            HStack(spacing: SBLayout.iconGap) {
                if isFolder { SBIconView(.folder, color: SBColor.accent) }
                Text(name).sbText(.eyebrowStrong)
                Spacer(minLength: 0)
                Text(count.formatted()).sbText(.meta)
                SBIconView(isOpen ? .chevronDown : .chevronRight, color: SBColor.textMuted)
                    .frame(width: SBSize.Icon.s, height: SBSize.Icon.s)
            }
            // Keeps space above the label once text outgrows the target at accessibility sizes.
            .padding(.top, SBSpace.s12)
            .padding(.bottom, SBLayout.labelGap)
            .frame(maxWidth: .infinity, minHeight: SBSize.touchTarget, alignment: .bottomLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle())
        .accessibilityLabel("\(isOpen ? "Collapse" : "Expand") \(name)")
        .accessibilityValue(count == 1 ? String(localized: "1 item") : String(localized: "\(count) items"))
        .accessibilityAddTraits(.isHeader)
    }

    private var actionsMenu: some View {
        Menu(content: actions) {
            // A hidden line of the label style gives the dots the strip's line box, so they stay
            // centered on the folder name at every text size.
            Text(verbatim: " ").sbText(.eyebrowStrong).hidden()
                .frame(maxWidth: .infinity)
                .overlay(alignment: .trailing) { SBIconView(.more, color: SBColor.textMuted) }
                .padding(.top, SBSpace.s12)
                .padding(.bottom, SBLayout.labelGap)
                .frame(width: SBSize.touchTarget, alignment: .bottom)
                .frame(minHeight: SBSize.touchTarget, alignment: .bottom)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(SBPressStyle(scales: true))
        .accessibilityLabel(String(localized: "\(name) actions"))
    }
}

extension SBFolderHeader where Actions == EmptyView {
    init(name: String, count: Int, isFolder: Bool = true, isOpen: Binding<Bool>) {
        self.init(name: name, count: count, isFolder: isFolder, isOpen: isOpen) { EmptyView() }
    }
}

// MARK: - Last-time comparison

/// Comparison with the last session — DESIGN.md §12.
nonisolated enum SBTrend: Hashable, Sendable {
    case more, same, less

    /// Heavier = more; at equal weight, more reps = more.
    init(weight: Double, reps: Int, lastWeight: Double, lastReps: Int) {
        if weight != lastWeight {
            self = weight > lastWeight ? .more : .less
        } else if reps != lastReps {
            self = reps > lastReps ? .more : .less
        } else {
            self = .same
        }
    }
}

struct SBTrendIcon: View {
    let trend: SBTrend

    var body: some View {
        Group {
            switch trend {
            case .more: SBIconView(.moreThanLast, color: SBColor.accent)
            case .same: SBIconView(.sameAsLast, color: SBColor.textMuted)
            case .less: SBIconView(.lessThanLast, color: SBColor.text)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private var label: String {
        switch trend {
        case .more: "More than last time"
        case .same: "Same as last time"
        case .less: "Less than last time"
        }
    }
}
