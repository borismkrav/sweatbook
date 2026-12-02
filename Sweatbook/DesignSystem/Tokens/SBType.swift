import SwiftUI
import UIKit
import CoreText

/// Typography tokens — DESIGN.md §3. Every piece of text uses one of these roles via `.sbText(_:)`.
///
/// Fonts: Inter Tight (300/400/500, variable) and IBM Plex Mono (400/500), bundled in Resources/Fonts.
/// Sizes are the design's at the default text size (Large) and scale with Dynamic Type, each
/// relative to the system text style closest to its role, so 11pt labels grow like captions and
/// titles grow less than body text, as system fonts do. Bold Text picks the next heavier weight.
struct SBTextStyle {
    enum Family { case sans, mono }
    enum Weight { case light, regular, medium }

    let family: Family
    let weight: Weight
    let size: CGFloat
    /// Letter spacing in em, as in DESIGN.md.
    let trackingEm: CGFloat
    /// Line height as a multiple of size; nil keeps the font's natural line height.
    let lineHeight: CGFloat?
    let uppercase: Bool
    /// Color used when the call site doesn't pass one.
    let defaultColor: Color
    /// The system style this one scales like; nil keeps the design size at every text size.
    let scalesLike: UIFont.TextStyle?

    init(_ family: Family, _ weight: Weight, size: CGFloat, tracking: CGFloat = 0,
         lineHeight: CGFloat? = nil, uppercase: Bool = false, color: Color = SBColor.text,
         scalesLike: UIFont.TextStyle?) {
        self.family = family
        self.weight = weight
        self.size = size
        self.trackingEm = tracking
        self.lineHeight = lineHeight
        self.uppercase = uppercase
        self.defaultColor = color
        self.scalesLike = scalesLike
    }

    /// The point size at a Dynamic Type size.
    func scaledSize(for dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        guard let scalesLike else { return size }
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(dynamicTypeSize))
        return UIFontMetrics(forTextStyle: scalesLike).scaledValue(for: size, compatibleWith: traits)
    }

    /// The font, metrics and spacing for one Dynamic Type size and Bold Text setting.
    func resolved(for dynamicTypeSize: DynamicTypeSize, bold: Bool) -> Resolved {
        Resolved(style: self, size: scaledSize(for: dynamicTypeSize), weight: bold ? weight.bolder : weight)
    }

    /// A style at a concrete size, so line spacing and trim follow the scaled font.
    struct Resolved {
        let font: Font
        let tracking: CGFloat
        /// Extra space between lines when the target line height is taller than the font's natural one.
        let lineSpacing: CGFloat
        /// Negative vertical padding that trims the font's natural leading down to a tighter target
        /// (CSS-style half-leading), so a 46pt / line-height 1 title occupies 46pt.
        let verticalTrim: CGFloat

        fileprivate init(style: SBTextStyle, size: CGFloat, weight: Weight) {
            let uiFont = SBFonts.font(style.family, weight, size: size)
            font = Font(uiFont)
            tracking = size * style.trackingEm
            if let lineHeight = style.lineHeight {
                lineSpacing = max(0, size * lineHeight - uiFont.lineHeight)
                verticalTrim = min(0, (size * lineHeight - uiFont.lineHeight) / 2)
            } else {
                lineSpacing = 0
                verticalTrim = 0
            }
        }
    }
}

private extension SBTextStyle.Weight {
    /// One step heavier, for Bold Text. Medium is the heaviest weight the brand uses.
    var bolder: Self {
        switch self {
        case .light: .regular
        case .regular, .medium: .medium
        }
    }
}

extension SBTextStyle {
    // MARK: Inter Tight

    /// Screen title. 46 / 300 / −0.035em / line-height 1.
    static let display = SBTextStyle(.sans, .light, size: 46, tracking: -0.035, lineHeight: 1,
                                     scalesLike: .largeTitle)
    /// A single cardio effort's time, the live screen's hero, read at arm's length mid-run.
    /// 88 / 300 / −0.04em / line-height 1. Doesn't scale: it is already larger than the largest
    /// accessibility size, and a bigger one would no longer fit an hour-long time on one line.
    static let clock = SBTextStyle(.sans, .light, size: 88, tracking: -0.04, lineHeight: 1, scalesLike: nil)
    /// Hero title inside a card, editable workout name. 32 / 300 / −0.03em / line-height 1.
    static let heading = SBTextStyle(.sans, .light, size: 32, tracking: -0.03, lineHeight: 1,
                                     scalesLike: .title1)
    /// Sheet title, profile name. 26 / 300 / −0.02em.
    static let title = SBTextStyle(.sans, .light, size: 26, tracking: -0.02, scalesLike: .title2)
    /// Item title in a list. 17 / 400.
    static let itemTitle = SBTextStyle(.sans, .regular, size: 17, scalesLike: .body)
    /// Item title for the current / today item. 17 / 500.
    static let itemTitleStrong = SBTextStyle(.sans, .medium, size: 17, scalesLike: .body)
    /// Inputs, rows inside sheets and settings. 16 / 400 / 0.01em.
    static let bodyLarge = SBTextStyle(.sans, .regular, size: 16, tracking: 0.01, scalesLike: .callout)
    /// Default body, list rows, option chips. 15 / 400 / 0.01em / line-height 1.45.
    static let body = SBTextStyle(.sans, .regular, size: 15, tracking: 0.01, lineHeight: 1.45, scalesLike: .subheadline)
    /// Helper and explanatory text, suggestion chips. 14 / 400 / 0.01em / line-height 1.45.
    static let bodySmall = SBTextStyle(.sans, .regular, size: 14, tracking: 0.01, lineHeight: 1.45, color: SBColor.textMuted,
                                       scalesLike: .footnote)

    // MARK: IBM Plex Mono

    /// "SWEATBOOK" and header wordmarks. 12 / 500 / 0.42em.
    static let wordmark = SBTextStyle(.mono, .medium, size: 12, tracking: 0.42, uppercase: true, scalesLike: .caption1)
    /// Eyebrow / section label. 11 / 400 / 0.22em.
    static let eyebrow = SBTextStyle(.mono, .regular, size: 11, tracking: 0.22, uppercase: true, color: SBColor.textMuted,
                                     scalesLike: .caption2)
    /// Emphasized label (folder header, "ASK COACH"). 11 / 500 / 0.2em.
    static let eyebrowStrong = SBTextStyle(.mono, .medium, size: 11, tracking: 0.2, uppercase: true, scalesLike: .caption2)
    /// Metadata lines, counts, tab labels. 11 / 400 / 0.12em.
    static let meta = SBTextStyle(.mono, .regular, size: 11, tracking: 0.12, uppercase: true, color: SBColor.textMuted,
                                  scalesLike: .caption2)
    /// Button label. 12 / 500 / 0.2em.
    static let button = SBTextStyle(.mono, .medium, size: 12, tracking: 0.2, uppercase: true, scalesLike: .caption1)
    /// Compact button label (filter chips, dashed add rows). 11 / 500 / 0.2em.
    static let buttonSmall = SBTextStyle(.mono, .medium, size: 11, tracking: 0.2, uppercase: true, scalesLike: .caption2)
    /// Inline values: weight × reps, durations, timers in rows. 12 / 400.
    static let value = SBTextStyle(.mono, .regular, size: 12, color: SBColor.textMuted, scalesLike: .caption1)
    /// The current item's value in a row of values (this week's volume). 12 / 500.
    static let valueStrong = SBTextStyle(.mono, .medium, size: 12, scalesLike: .caption1)
    /// Prominent numbers: rest timer, token counts. 20 / 500 / −0.03em.
    static let number = SBTextStyle(.mono, .medium, size: 20, tracking: -0.03, scalesLike: .title3)
}

// MARK: - Applying a style

extension View {
    /// Applies a typography token. Pass `color` only to choose a different color token.
    func sbText(_ style: SBTextStyle, color: Color? = nil) -> some View {
        modifier(SBTextModifier(style: style, color: color ?? style.defaultColor))
    }
}

private struct SBTextModifier: ViewModifier {
    let style: SBTextStyle
    let color: Color
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.legibilityWeight) private var legibilityWeight

    func body(content: Content) -> some View {
        let resolved = style.resolved(for: dynamicTypeSize, bold: legibilityWeight == .bold)
        content
            .font(resolved.font)
            .tracking(resolved.tracking)
            .textCase(style.uppercase ? .uppercase : nil)
            .foregroundStyle(color)
            .lineSpacing(resolved.lineSpacing)
            .padding(.vertical, resolved.verticalTrim)
    }
}

// MARK: - Font loading

enum SBFonts {
    private static let interTight = "InterTight-Regular"
    private static let plexMonoRegular = "IBMPlexMono-Regular"
    private static let plexMonoMedium = "IBMPlexMono-Medium"
    private static let fontFiles = ["InterTight-Variable", "IBMPlexMono-Regular", "IBMPlexMono-Medium"]

    /// Registers the bundled fonts once. Runs lazily on first use so previews work without app setup.
    private static let registered: Bool = {
        for name in fontFiles {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else {
                assertionFailure("Missing bundled font \(name).ttf")
                continue
            }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return true
    }()

    private struct Key: Hashable {
        let family: SBTextStyle.Family
        let weight: SBTextStyle.Weight
        let size: CGFloat
    }

    /// Text views resolve their font on every update; building a variable-font descriptor each time
    /// would make scrolling pay for it.
    private static var cache: [Key: UIFont] = [:]

    static func font(_ family: SBTextStyle.Family, _ weight: SBTextStyle.Weight, size: CGFloat) -> UIFont {
        let key = Key(family: family, weight: weight, size: size)
        if let cached = cache[key] { return cached }
        let font = makeFont(family, weight, size: size)
        cache[key] = font
        return font
    }

    private static func makeFont(_ family: SBTextStyle.Family, _ weight: SBTextStyle.Weight, size: CGFloat) -> UIFont {
        _ = registered
        switch family {
        case .sans:
            let wght: CGFloat = switch weight {
            case .light: 300
            case .regular: 400
            case .medium: 500
            }
            let wghtAxis = 0x7767_6874 // 'wght'
            let descriptor = UIFontDescriptor(fontAttributes: [
                .name: interTight,
                UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [wghtAxis: wght],
            ])
            return UIFont(descriptor: descriptor, size: size)
        case .mono:
            let name = weight == .medium ? plexMonoMedium : plexMonoRegular
            return UIFont(name: name, size: size) ?? .monospacedSystemFont(ofSize: size, weight: weight == .medium ? .medium : .regular)
        }
    }
}
