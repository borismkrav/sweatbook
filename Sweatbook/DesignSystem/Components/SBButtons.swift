import SwiftUI

/// Button heights — DESIGN.md §6.
enum SBButtonSize {
    /// Inside a sheet.
    case compact
    /// Standard.
    case regular
    /// Pinned action bar (e.g. Log set).
    case large

    var height: CGFloat {
        switch self {
        case .compact: SBSize.Control.buttonCompact
        case .regular: SBSize.Control.button
        case .large: SBSize.Control.buttonLarge
        }
    }
}

/// Tobacco fill, `onAccent` label. Disabled: `line` outline with a muted label
/// (put the reason in the label, e.g. "ADD A NAME TO SAVE").
struct SBPrimaryButtonStyle: ButtonStyle {
    var size: SBButtonSize = .regular
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .sbText(.button, color: isEnabled ? SBColor.onAccent : SBColor.textMuted)
            .multilineTextAlignment(.center)
            .padding(.vertical, SBSpace.s8)
            .frame(maxWidth: .infinity)
            .frame(minHeight: size.height)
            .background {
                RoundedRectangle(cornerRadius: SBRadius.box)
                    .fill(isEnabled ? SBColor.accent : .clear)
            }
            .overlay {
                if !isEnabled {
                    RoundedRectangle(cornerRadius: SBRadius.box)
                        .strokeBorder(SBColor.line, lineWidth: SBStroke.hairline)
                }
            }
            .contentShape(Rectangle())
            .sbPressFeedback(configuration.isPressed, scales: true)
    }
}

/// `line` outline, `text` label.
struct SBSecondaryButtonStyle: ButtonStyle {
    var size: SBButtonSize = .regular
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .sbText(.button, color: isEnabled ? SBColor.text : SBColor.textMuted)
            .multilineTextAlignment(.center)
            .padding(.vertical, SBSpace.s8)
            .frame(maxWidth: .infinity)
            .frame(minHeight: size.height)
            .overlay {
                RoundedRectangle(cornerRadius: SBRadius.box)
                    .strokeBorder(SBColor.line, lineWidth: SBStroke.hairline)
            }
            .contentShape(Rectangle())
            .sbPressFeedback(configuration.isPressed, scales: true)
    }
}

/// Text-only mono action, tobacco (e.g. DONE in a sheet header, CHANGE PHOTO).
struct SBTextButtonStyle: ButtonStyle {
    var color: Color = SBColor.accent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .sbText(.button, color: color)
            .frame(minHeight: SBSize.touchTarget)
            .contentShape(Rectangle())
            .sbPressFeedback(configuration.isPressed, scales: false)
    }
}

/// Dashed outline "add" row with a tobacco plus (e.g. NEW FOLDER, ADD FROM LIBRARY).
/// Without the plus it shows a value that's been picked (Choose date once a day is chosen).
struct SBDashedButtonStyle: ButtonStyle {
    var showsAdd = true

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: SBSpace.s10) {
            if showsAdd { SBIconView(.add, size: SBSize.Icon.s, color: SBColor.accent) }
            configuration.label.sbText(.buttonSmall)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, SBSpace.s16)
        .frame(maxWidth: .infinity)
        .frame(minHeight: SBSize.Control.row)
        .overlay {
            RoundedRectangle(cornerRadius: SBRadius.box)
                .strokeBorder(SBColor.line, style: StrokeStyle(lineWidth: SBStroke.hairline, dash: SBStroke.dash))
        }
        .contentShape(Rectangle())
        .sbPressFeedback(configuration.isPressed, scales: true)
    }
}

/// Outlined tobacco action in a row (Plan's BEGIN).
struct SBOutlineAccentButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .sbText(.buttonSmall, color: SBColor.accent)
            .padding(.horizontal, SBSpace.s16)
            .frame(minHeight: SBSize.touchTarget)
            .overlay { RoundedRectangle(cornerRadius: SBRadius.box).strokeBorder(SBColor.accent, lineWidth: SBStroke.hairline) }
            .contentShape(Rectangle())
            .sbPressFeedback(configuration.isPressed, scales: true)
    }
}

/// 44pt icon-only button. Always pass an accessibility label.
struct SBIconButton: View {
    enum Style {
        /// No border (back, row actions, dictation).
        case plain
        /// 1px `line` circle (e.g. New workout +).
        case circle
    }

    let icon: SBIcon
    let label: String
    var style: Style = .plain
    var color: Color = SBColor.text
    var alignment: Alignment = .center
    let action: () -> Void

    init(_ icon: SBIcon, label: String, style: Style = .plain, color: Color = SBColor.text,
         alignment: Alignment = .center, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.style = style
        self.color = color
        self.alignment = alignment
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            SBIconView(icon, color: color)
                .frame(width: SBSize.touchTarget, height: SBSize.touchTarget, alignment: alignment)
                .background { background }
                .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle(scales: true))
        .accessibilityLabel(label)
    }

    @ViewBuilder private var background: some View {
        switch style {
        case .plain:
            EmptyView()
        case .circle:
            Circle().strokeBorder(SBColor.line, lineWidth: SBStroke.hairline)
        }
    }
}

/// Slim rectangular action beside a field or inside a text box (send, ask, build).
/// Draws 32pt tall but keeps a 44pt touch target. Disabled fill falls back to a
/// `line` outline with a muted label, like `SBPrimaryButtonStyle`.
struct SBActionButton: View {
    enum Style {
        /// Tobacco fill, `onAccent` content.
        case fill
        /// 1px tobacco outline, tobacco content.
        case outline
    }

    let title: String?
    let icon: SBIcon
    let label: String
    var style: Style = .fill
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    init(_ title: String? = nil, icon: SBIcon = .send, label: String, style: Style = .fill,
         action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.label = label
        self.style = style
        self.action = action
    }

    private var isFilled: Bool { style == .fill && isEnabled }

    private var contentColor: Color {
        guard isEnabled else { return SBColor.textMuted }
        return style == .fill ? SBColor.onAccent : SBColor.accent
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: SBSpace.s10) {
                if let title { Text(title) }
                SBIconView(icon, color: contentColor)
            }
            .sbText(.buttonSmall, color: contentColor)
            .padding(.horizontal, SBSpace.s16)
            .frame(minWidth: SBSize.Control.actionMinWidth, minHeight: SBSize.Control.option)
            .background {
                RoundedRectangle(cornerRadius: SBRadius.box).fill(isFilled ? SBColor.accent : .clear)
            }
            .overlay {
                if !isFilled {
                    RoundedRectangle(cornerRadius: SBRadius.box)
                        .strokeBorder(isEnabled ? SBColor.accent : SBColor.line, lineWidth: SBStroke.hairline)
                }
            }
            .frame(minHeight: SBSize.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle(scales: true))
        .accessibilityLabel(label)
    }
}

/// Plain style that only adds the shared pressed feedback. Rows keep the default (dim only);
/// compact controls such as chips and segments pass `scales: true` to also sink under the finger.
struct SBPressStyle: ButtonStyle {
    var scales = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.sbPressFeedback(configuration.isPressed, scales: scales)
    }
}

extension View {
    /// The one pressed state every button style uses: dims, and when `scales` is on, sinks to
    /// `SBPressed.scale`. Scaling is skipped with Reduce Motion.
    func sbPressFeedback(_ isPressed: Bool, scales: Bool) -> some View {
        modifier(SBPressFeedback(isPressed: isPressed, scales: scales))
    }
}

private struct SBPressFeedback: ViewModifier {
    let isPressed: Bool
    let scales: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isPressed ? SBPressed.opacity : 1)
            .scaleEffect(isPressed && scales && !reduceMotion ? SBPressed.scale : 1)
            .animation(SBMotion.press, value: isPressed)
    }
}

extension ButtonStyle where Self == SBPrimaryButtonStyle {
    static var sbPrimary: SBPrimaryButtonStyle { SBPrimaryButtonStyle() }
    static func sbPrimary(_ size: SBButtonSize) -> SBPrimaryButtonStyle { SBPrimaryButtonStyle(size: size) }
}

extension ButtonStyle where Self == SBSecondaryButtonStyle {
    static var sbSecondary: SBSecondaryButtonStyle { SBSecondaryButtonStyle() }
    static func sbSecondary(_ size: SBButtonSize) -> SBSecondaryButtonStyle { SBSecondaryButtonStyle(size: size) }
}

extension ButtonStyle where Self == SBTextButtonStyle {
    static var sbText: SBTextButtonStyle { SBTextButtonStyle() }
}

extension ButtonStyle where Self == SBDashedButtonStyle {
    static var sbDashed: SBDashedButtonStyle { SBDashedButtonStyle() }
    static func sbDashed(showsAdd: Bool) -> SBDashedButtonStyle { SBDashedButtonStyle(showsAdd: showsAdd) }
}
