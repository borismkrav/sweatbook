import SwiftUI

// MARK: - Bottom sheet

extension View {
    /// Bottom sheet — DESIGN.md §5, §8: `scrim` behind, `surface` panel, 16pt top corners,
    /// 40×4 grabber, 24pt side / 34pt bottom padding. Covers the tab bar. Tap the scrim or drag down to close.
    /// However it closes (drag, scrim, a picked option, or `isPresented` set to false after a save),
    /// the panel slides away before the cover goes. Anything that presents next (a dialog, the
    /// photo picker, another sheet) goes in `onDismiss`, which runs once the cover is gone, the
    /// same contract as SwiftUI's `.sheet(onDismiss:)`.
    func sbSheet<SheetContent: View>(
        isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> SheetContent
    ) -> some View {
        modifier(SBSheetPresenter(isPresented: isPresented, onDismiss: onDismiss, sheetContent: content))
    }

    /// Bottom sheet driven by an optional item, for screens with several different sheets.
    func sbSheet<Item: Identifiable, SheetContent: View>(
        item: Binding<Item?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (Item) -> SheetContent
    ) -> some View {
        modifier(SBItemSheetPresenter(item: item, onDismiss: onDismiss, sheetContent: content))
    }
}

/// Closes the bottom sheet the view is in, with the same slide-out as a drag. Read it from the
/// environment: `@Environment(\.sbDismissSheet) private var dismissSheet`.
struct SBSheetDismissAction {
    fileprivate let close: (_ afterSelection: Bool) -> Void

    func callAsFunction() { close(false) }

    /// Closes after `SBMotion.selectionPause`, so a picked option is seen selected first.
    func afterSelection() { close(true) }
}

extension EnvironmentValues {
    @Entry var sbDismissSheet = SBSheetDismissAction { _ in }
}

/// Keeps the full-screen cover up while the panel animates out. Closing the cover straight away
/// (the old behaviour when `isPresented` went false) made the sheet vanish in one frame.
private struct SBSheetPresenter<SheetContent: View>: ViewModifier {
    @Binding var isPresented: Bool
    let onDismiss: (() -> Void)?
    let sheetContent: () -> SheetContent
    @State private var isCovered = false

    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: $isCovered, onDismiss: onDismiss) {
                SBSheetContainer(isPresented: $isPresented, isCovered: $isCovered, content: sheetContent)
                    .presentationBackground(.clear)
            }
            .transaction { $0.disablesAnimations = true }
            .onChange(of: isPresented, initial: true) { _, presented in
                if presented { isCovered = true }
            }
    }
}

/// Holds on to the last item so the sheet keeps its content while it slides out after the item
/// has been cleared.
private struct SBItemSheetPresenter<Item: Identifiable, SheetContent: View>: ViewModifier {
    @Binding var item: Item?
    let onDismiss: (() -> Void)?
    let sheetContent: (Item) -> SheetContent
    @State private var shownItem: Item?

    func body(content: Content) -> some View {
        content
            .sbSheet(isPresented: Binding(get: { item != nil }, set: { if !$0 { item = nil } }), onDismiss: {
                shownItem = nil
                onDismiss?()
            }) {
                if let value = item ?? shownItem { sheetContent(value) }
            }
            .onChange(of: item?.id, initial: true) {
                if let item { shownItem = item }
            }
    }
}

private struct SBSheetContainer<SheetContent: View>: View {
    @Binding var isPresented: Bool
    @Binding var isCovered: Bool
    @ViewBuilder let content: () -> SheetContent

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    /// A pick asked to close: the panel stays up, untouchable, for `SBMotion.selectionPause` so the
    /// selected state and its haptic land before it slides away.
    @State private var closingAfterSelection = false
    @State private var drag: CGFloat = 0
    /// Scrolling stays off while the content fits, so a drag anywhere on the panel closes it.
    @State private var overflows = false

    var body: some View {
        ZStack(alignment: .bottom) {
            SBColor.scrim
                .ignoresSafeArea()
                .opacity(shown ? 1 : 0)
                .onTapGesture { close() }
                .accessibilityLabel("Close")
                .accessibilityAddTraits(.isButton)

            if shown {
                VStack(spacing: 0) {
                    Capsule()
                        .fill(SBColor.line)
                        .frame(width: SBSize.Grabber.width, height: SBSize.Grabber.height)
                        .padding(.bottom, SBLayout.sheetGrabberGap)
                        .accessibilityHidden(true)
                    // One content instance only: two copies (e.g. ViewThatFits) would each own their
                    // state, so a text field would lose its text and focus when the keyboard flips them.
                    ScrollView {
                        content().frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollIndicators(.hidden)
                    .scrollDisabled(!overflows)
                    .onScrollGeometryChange(for: Bool.self) { geometry in
                        geometry.contentSize.height > geometry.containerSize.height
                    } action: { _, overflows in
                        self.overflows = overflows
                    }
                }
                .padding(.top, SBLayout.sheetTopPadding)
                .padding(.horizontal, SBLayout.sideMargin)
                .padding(.bottom, SBLayout.bottomPin)
                .frame(maxWidth: .infinity)
                .modifier(SBHeightCap(maxHeight: SBSize.Sheet.maxHeight))
                .background(
                    UnevenRoundedRectangle(topLeadingRadius: SBRadius.sheet, topTrailingRadius: SBRadius.sheet)
                        .fill(SBColor.surface)
                        .ignoresSafeArea(edges: .bottom)
                )
                .offset(y: max(0, drag))
                .gesture(
                    DragGesture()
                        .onChanged { drag = $0.translation.height }
                        .onEnded { value in
                            if value.translation.height > SBSize.Sheet.dismissDrag {
                                close()
                            } else {
                                withAnimation(SBMotion.standard) { drag = 0 }
                            }
                        }
                )
                .transition(reduceMotion ? .opacity : .move(edge: .bottom))
                .allowsHitTesting(!closingAfterSelection)
                .accessibilityAddTraits(.isModal)
                // The VoiceOver two-finger scrub closes it, as it would a system sheet.
                .accessibilityAction(.escape) { close() }
                .environment(\.sbDismissSheet, SBSheetDismissAction { afterSelection in
                    if afterSelection { closingAfterSelection = true } else { close() }
                })
            }
        }
        // Container only, not the keyboard: the panel must rise above the keyboard, or its fields sit
        // under the AutoFill bar and taps meant for them open the password manager instead.
        .ignoresSafeArea(.container, edges: .bottom)
        .onAppear { withAnimation(SBMotion.standard) { shown = true } }
        .onChange(of: isPresented) { _, presented in
            if presented {
                closingAfterSelection = false
                withAnimation(SBMotion.standard) { shown = true }
            } else {
                close()
            }
        }
        .task(id: closingAfterSelection) {
            guard closingAfterSelection else { return }
            try? await Task.sleep(for: .seconds(SBMotion.selectionPause))
            close()
        }
    }

    /// Slides the panel out, then clears the caller's flag and drops the cover. Safe to call more
    /// than once: a pick that both sets the caller's state and asks to close only animates once.
    private func close() {
        guard shown else { return }
        withAnimation(SBMotion.standard) { shown = false } completion: {
            // Reopened while closing: keep the cover up.
            guard !shown else { return }
            closingAfterSelection = false
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                isPresented = false
                isCovered = false
            }
        }
    }
}

/// Caps a view's height without stretching it: the view gets its ideal height, up to `maxHeight` and
/// the offered height. A plain `.frame(maxHeight:)` would expand to fill the offered space, and a
/// scroll view inside would too; this lets the sheet hug short content and scroll long content.
private struct SBHeightCap: ViewModifier {
    let maxHeight: CGFloat

    func body(content: Content) -> some View {
        CapLayout(maxHeight: maxHeight) { content }
    }

    private struct CapLayout: Layout {
        let maxHeight: CGFloat

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            guard let subview = subviews.first else { return .zero }
            let ideal = subview.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
            let height = min(ideal.height, proposal.height ?? maxHeight, maxHeight)
            return subview.sizeThatFits(ProposedViewSize(width: proposal.width, height: height))
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        }
    }
}

/// Sheet header: optional eyebrow, title, optional trailing action (e.g. DONE), optional subtitle.
struct SBSheetHeader: View {
    let title: String
    var eyebrow: String?
    var subtitle: String?
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: SBLayout.labelGap) {
            if let eyebrow { Text(eyebrow).sbText(.eyebrow) }
            HStack {
                Text(title).sbText(.title)
                Spacer(minLength: SBSpace.s12)
                if let actionTitle, let action {
                    Button(actionTitle, action: action).buttonStyle(.sbText)
                }
            }
            if let subtitle { Text(subtitle).sbText(.body, color: SBColor.textMuted) }
        }
    }
}

// MARK: - Tab bar

/// The four tabs — DESIGN.md §8. There is no Log tab.
enum SBTab: CaseIterable, Hashable {
    case home, plan, coach, settings

    var title: String {
        switch self {
        case .home: "Home"
        case .plan: "Plan"
        case .coach: "Coach"
        case .settings: "Settings"
        }
    }

    var icon: SBIcon {
        switch self {
        case .home: .home
        case .plan: .plan
        case .coach: .coach
        case .settings: .settings
        }
    }
}

/// 88pt bottom tab bar (incl. 22pt home-indicator padding), `bg` with a top rule.
/// Active tab: tobacco filled icon, `text` label. Inactive: muted outline icon and label.
struct SBTabBar: View {
    @Binding var selection: SBTab

    /// Icon → label gap inside a tab.
    private static let itemGap = SBSpace.s8

    var body: some View {
        HStack(spacing: 0) {
            ForEach(SBTab.allCases, id: \.self) { tab in
                let isOn = tab == selection
                Button { selection = tab } label: {
                    VStack(spacing: Self.itemGap) {
                        SBIconView(tab.icon, variant: isOn ? .filled : .outline,
                                   color: isOn ? SBColor.accent : SBColor.textMuted)
                        Text(tab.title).sbText(.meta, color: isOn ? SBColor.text : SBColor.textMuted)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityShowsLargeContentViewer()
            }
        }
        // A fixed-height bar can't grow with text, so its labels stop growing at XX Large, where
        // "SETTINGS" still fits a quarter of the narrowest phone. Beyond that, as in the system tab
        // bar, a long press shows the tab in the Large Content Viewer.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal, SBSpace.s4)
        .padding(.bottom, SBLayout.homeIndicatorPadding)
        .frame(height: SBLayout.tabBarHeight)
        .background(SBColor.bg)
        .sbRuleAbove()
    }
}
