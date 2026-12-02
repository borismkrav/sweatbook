import SwiftUI
import UIKit

/// Color tokens — DESIGN.md §2. The only colors any view may use.
///
/// Rules: one accent (tobacco). `oud` and `smoke` are for workout-type shapes only,
/// never text. Never put body text in `accent` on `surface` below 14pt.
enum SBColor {
    /// Screen background, tab bar.
    static let bg = Color(hex: 0x120F0D)
    /// Cards, highlighted rows, bottom sheets.
    static let surface = Color(hex: 0x1B1714)
    /// Decorative oud fills, inactive pie / progress / chart track.
    static let surfaceDeep = Color(hex: 0x2A1812)
    /// Borders, dividers, outlines of inactive controls. Under Increase Contrast it lifts to 3.6:1
    /// on `surface`, so field and button outlines stay visible.
    static let line = Color(hex: 0x2E2823, increasedContrast: 0x776F65)
    /// Primary text (parchment).
    static let text = Color(hex: 0xE4D9C8)
    /// Labels, secondary text, inactive icons. Passes 4.5:1 on `bg` and `surface`; 7:1 under
    /// Increase Contrast.
    static let textMuted = Color(hex: 0x94897A, increasedContrast: 0xACA191)
    /// Tobacco. Primary buttons, active states, selection, Strength.
    static let accent = Color(hex: 0xA8763E)
    /// Text and icons on tobacco fills.
    static let onAccent = Color(hex: 0x120F0D)
    /// Cardio. Shapes only, never text.
    static let oud = Color(hex: 0x7A4433)
    /// Delete and remove actions (text and icons). Oud's hue lifted to pass 4.5:1 on `bg`,
    /// `surface` and `surfaceDeep`, so destructive actions still read as the Cardio family.
    static let destructive = Color(hex: 0xBB745D)
    /// Mobility. Shapes only, never text.
    static let smoke = Color(hex: 0x6B655E)
    /// Behind bottom sheets.
    static let scrim = Color(red: 8 / 255, green: 6 / 255, blue: 5 / 255).opacity(0.72)
}

private extension Color {
    /// Token definitions only. Views never construct colors from hex.
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    /// A color that switches to a stronger value while Increase Contrast is on.
    init(hex: UInt32, increasedContrast: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(rgb: traits.accessibilityContrast == .high ? increasedContrast : hex)
        })
    }
}

private extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255,
                  blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}
