import SwiftUI

/// Motion tokens. Every animation, press effect and timed pause comes from here, so the app moves
/// one way everywhere. Reduce Motion is honoured where these are applied: moves become fades and
/// press scaling is dropped.
enum SBMotion {
    /// Sheets sliding in and out, selection fills and checkmarks.
    static let standard = Animation.snappy
    /// Pressed state in and out. Shorter than `standard` so it never trails the finger.
    static let press = Animation.snappy(duration: 0.18)
    /// How long a picked option stays on screen before its sheet slides away, so the pick is seen
    /// landing instead of the sheet vanishing under the finger.
    static let selectionPause: Double = 0.15
}

extension View {
    /// How every pushed screen comes and goes: a quick crossfade. Apply it to
    /// each `navigationDestination`'s content so the whole app moves one way. The back swipe still
    /// works, and a fade needs no change under Reduce Motion.
    func sbPushTransition() -> some View {
        navigationTransition(.crossFade)
    }
}

/// Pressed state shared by every button style.
enum SBPressed {
    static let opacity: Double = 0.7
    /// Compact controls (buttons, chips, segments) sink slightly under the finger. Full-width rows
    /// only dim, the way iOS lists highlight rather than move.
    static let scale: CGFloat = 0.97
}

/// Emphasis by size: the exercise being logged in a superset stands slightly forward of its partner.
enum SBScale {
    static let current: CGFloat = 1.03
    static let waiting: CGFloat = 0.94
}
