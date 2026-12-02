import SwiftUI

/// Spacing scale — DESIGN.md §4. Every padding, gap and margin comes from here.
///
/// The scale is closed: 4 · 6 · 8 · 10 · 12 · 14 · 16 · 18 · 20 · 24 · 28 · 32.
/// A value between steps snaps to the nearest step (ties round up).
enum SBSpace {
    static let s4: CGFloat = 4
    static let s6: CGFloat = 6
    static let s8: CGFloat = 8
    static let s10: CGFloat = 10
    static let s12: CGFloat = 12
    static let s14: CGFloat = 14
    static let s16: CGFloat = 16
    static let s18: CGFloat = 18
    static let s20: CGFloat = 20
    static let s24: CGFloat = 24
    static let s28: CGFloat = 28
    static let s32: CGFloat = 32
}

/// Named layout roles — DESIGN.md §4. Prefer these over raw scale steps when the role fits.
enum SBLayout {
    /// Left and right screen margin.
    static let sideMargin = SBSpace.s24
    /// Gap between major sections on a screen.
    static let sectionGap = SBSpace.s28
    /// Larger section gap, used before a group that starts a new topic.
    static let sectionGapLarge = SBSpace.s32
    /// Label (eyebrow) → its content.
    static let labelGap = SBSpace.s8
    /// Label → content when the content is a control group (chips, fields).
    static let labelGapLarge = SBSpace.s12
    /// Header row → first content below it.
    static let headerGap = SBSpace.s24
    /// Padding inside a card.
    static let cardPadding = SBSpace.s20
    /// Left and right padding inside a grouped section (`SBSection`): its rows, label and footnote.
    static let groupPadding = SBSpace.s16
    /// Padding inside a compact card (e.g. Ask Coach box).
    static let cardPaddingCompact = SBSpace.s16
    /// Gap between an icon and its label inside a row or button.
    static let iconGap = SBSpace.s12
    /// Gap between an icon and its label inside a compact chip or eyebrow.
    static let iconGapCompact = SBSpace.s6
    /// Gap between chips in a wrapping group.
    static let chipGap = SBSpace.s8
    /// Gap between chips in a dense filter row.
    static let chipGapCompact = SBSpace.s6
    /// Horizontal padding inside a chip.
    static let chipPadding = SBSpace.s14
    /// Horizontal padding inside a compact chip.
    static let chipPaddingCompact = SBSpace.s10
    /// Horizontal padding inside a text field.
    static let fieldPadding = SBSpace.s14
    /// Bottom sheet: padding above the grabber.
    static let sheetTopPadding = SBSpace.s12
    /// Bottom sheet: grabber → sheet title.
    static let sheetGrabberGap = SBSpace.s14

    // Fixed frame metrics (DESIGN.md §4). Not spacing steps; they size chrome.

    /// Header row height.
    static let headerHeight: CGFloat = 44
    /// Bottom tab bar total height, including `homeIndicatorPadding`.
    static let tabBarHeight: CGFloat = 88
    /// Padding under tab bar items, reserved for the home indicator.
    static let homeIndicatorPadding: CGFloat = 22
    /// Distance from the screen bottom to a pinned primary action, and the bottom padding of sheets.
    static let bottomPin: CGFloat = 34
}
