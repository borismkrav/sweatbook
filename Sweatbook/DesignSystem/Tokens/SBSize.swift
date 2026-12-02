import SwiftUI

/// Dimension tokens — DESIGN.md §4–6. Every fixed width/height comes from here.
enum SBSize {
    /// Minimum hit area for anything tappable, even when the visible element is smaller.
    static let touchTarget: CGFloat = 44

    /// Icon glyph sizes (the drawn box, not the hit area).
    enum Icon {
        static let xs: CGFloat = 10
        static let s: CGFloat = 12
        static let m: CGFloat = 14
        static let l: CGFloat = 16
        static let xl: CGFloat = 20
        /// Tall, narrow glyphs (back chevron, microphone): their height.
        static let tall: CGFloat = 18
        /// The brand mark (Coach's thinking indicator). Larger than the line icons so its
        /// dumbbell plates stay distinct.
        static let brandMark: CGFloat = 24
    }

    /// Workout-type mark sizes (square / circle / triangle / line).
    enum Mark {
        /// Inside filter chips and legends.
        static let xs: CGFloat = 10
        /// Beside an eyebrow label.
        static let s: CGFloat = 12
        /// List rows (drawn inside a `slot`).
        static let m: CGFloat = 14
        /// Month calendar day (drawn inside a `cell`).
        static let l: CGFloat = 26
        /// Fixed column a list-row mark sits in, so titles align.
        static let slot: CGFloat = 20
        /// Fixed box a calendar mark sits in.
        static let cell: CGFloat = 28
    }

    /// Exercise picture leading a list row (photo, or the muscle-group body map).
    enum Thumbnail {
        /// At the default text size; scales with Dynamic Type.
        static let row: CGFloat = 44
        /// Largest it grows at accessibility text sizes, so it stays inside a 60pt row.
        static let rowMax: CGFloat = 52
    }

    /// Heights of rows, fields and buttons.
    enum Control {
        /// Filter and suggestion chips. Drawn height only; the hit target stays 44.
        static let chip: CGFloat = 28
        /// Option chips and segmented controls. Drawn height only; the hit target stays 44.
        static let option: CGFloat = 32
        /// Icon buttons and other compact controls.
        static let compact: CGFloat = 44

        /// Dense list inside a card (e.g. exercise preview on Home).
        static let rowCompact: CGFloat = 34
        /// Standard list row, settings row, disclosure row, dashed add row.
        static let row: CGFloat = 48
        /// Folder header, radio-list row in a sheet.
        static let rowTall: CGFloat = 52
        /// Set row, exercise picker row.
        static let rowLarge: CGFloat = 60
        /// Day row in Plan, model choice row in Settings.
        static let rowXLarge: CGFloat = 64
        /// Minimum height of a two/three-line item row (e.g. workout in a list).
        static let rowItem: CGFloat = 84

        /// Text field inside a sheet or card.
        static let fieldCompact: CGFloat = 52
        /// Primary text field.
        static let field: CGFloat = 56
        /// Short multi-line text box.
        static let textAreaCompact: CGFloat = 84
        /// Multi-line text box (e.g. goals).
        static let textArea: CGFloat = 132

        /// Minimum width of a slim action button (`SBActionButton`).
        static let actionMinWidth: CGFloat = 52
        /// Button inside a sheet.
        static let buttonCompact: CGFloat = 52
        /// Standard primary / secondary button.
        static let button: CGFloat = 56
        /// Pinned primary action bar (e.g. Log set).
        static let buttonLarge: CGFloat = 60
    }

    /// Circular elements.
    enum Circle {
        /// Dictation and submit circles, drawn inside a 44pt target.
        static let dictation: CGFloat = 30
        /// Camera badge on the profile avatar.
        static let badge: CGFloat = 36
        /// Avatar in a list row.
        static let avatarSmall: CGFloat = 40
        /// Avatar on the Settings profile row.
        static let avatarRow: CGFloat = 56
        /// Icon button.
        static let iconButton: CGFloat = 44
        /// Play / start button.
        static let play: CGFloat = 56
        /// Profile avatar.
        static let avatarLarge: CGFloat = 128
    }

    /// Switch (DESIGN.md §6).
    enum Switch {
        static let width: CGFloat = 52
        static let height: CGFloat = 30
        static let knob: CGFloat = 24
    }

    /// Bottom sheet grabber.
    enum Grabber {
        static let width: CGFloat = 40
        static let height: CGFloat = 4
    }

    /// Bottom sheet.
    enum Sheet {
        static let maxHeight: CGFloat = 720
        /// Drag distance that closes a sheet (gesture threshold, not drawn).
        static let dismissDrag: CGFloat = 120
    }

    /// Thin progress bars: live-session exercise segments and the rest timer.
    enum Progress {
        static let height: CGFloat = 3
        /// Gap between exercise segments.
        static let segmentGap: CGFloat = SBSpace.s4
    }

    /// Live session set list (DESIGN.md §12).
    enum SetList {
        /// Set-number column.
        static let numberColumn: CGFloat = 20
    }

    /// Charts (Home).
    enum Chart {
        /// Width of a weekly volume bar.
        static let barWidth: CGFloat = 30
        /// Height of one stacked block in a volume bar.
        static let barBlock: CGFloat = 14
        /// Gap between stacked blocks.
        static let barBlockGap: CGFloat = SBSpace.s4
    }
}

/// Corner radius tokens — DESIGN.md §5.
enum SBRadius {
    /// Every rectangle: cards, inputs, buttons, chips, segments, marks.
    static let box: CGFloat = 2
    /// Bottom sheet, top corners only.
    static let sheet: CGFloat = 16
}

/// Stroke tokens — DESIGN.md §5, §7.
enum SBStroke {
    /// Borders, dividers, thin icon lines.
    static let hairline: CGFloat = 1
    /// Emphasized icon lines (navigation, arrows, checks).
    static let emphasis: CGFloat = 1.25
    /// Dash pattern for "add" and placeholder outlines.
    static let dash: [CGFloat] = [3, 3]
}
