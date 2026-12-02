import SwiftData
import SwiftUI
import UIKit

/// Screens pushed onto a tab's navigation stack. Pushed screens hide the tab bar, except the live
/// session, which keeps it so the workout can be left running while using the rest of the app (DESIGN.md §8).
/// Routes carry identifiers, never model objects, so a stack can be rebuilt from stored state.
enum AppRoute: Hashable {
    /// 14 Profile.
    case profile
    /// 06 Exercise library.
    case exerciseLibrary
    /// 07 New exercise, or editing an existing one.
    case exerciseEditor(PersistentIdentifier?)
    /// 08 Equipment.
    case equipment
    /// 11 Workouts.
    case workouts
    /// 09 Build workout: a new workout, or editing one.
    case workoutBuilder(WorkoutBuilderRoute)
    /// 02 Plan › a single exercise: on this day, or on a date chosen after picking when nil.
    case planExercise(Date?)
    /// 03 Live session for an in-progress session.
    case liveSession(PersistentIdentifier)
    /// 13 Coach session — an existing conversation.
    case coachSession(PersistentIdentifier)
}

/// How Build workout opens.
struct WorkoutBuilderRoute: Hashable {
    var workoutID: PersistentIdentifier?
    /// Plan the new workout on this day (from Plan).
    var plannedDate: Date?
}

/// Pushes a route onto the current tab's stack. Back / Cancel / Save / End pop it (iOS stack).
struct NavigateAction {
    let push: (AppRoute) -> Void
    func callAsFunction(_ route: AppRoute) { push(route) }
}

/// Closes the current screen and opens Plan on the week containing a date, so a workout just
/// planned shows where it landed.
struct ShowInPlanAction {
    let show: (Date) -> Void
    func callAsFunction(_ date: Date) { show(date) }
}

extension EnvironmentValues {
    @Entry var navigate = NavigateAction { _ in }
    @Entry var showInPlan = ShowInPlanAction { _ in }
}

/// Root: four tabs, each with its own navigation stack, and the custom tab bar.
struct ContentView: View {
    @State private var tab: SBTab = .home
    /// A day Plan should bring into view; Plan clears it once shown.
    @State private var planFocus: Date?
    /// Typed rather than `NavigationPath` so the top screen can decide whether the tab bar shows.
    @State private var paths: [SBTab: [AppRoute]] = Dictionary(
        uniqueKeysWithValues: SBTab.allCases.map { ($0, []) }
    )
    @State private var saveFailure = SaveFailureReporter.shared

    /// The tab bar shows on tab roots and on the live session.
    private var tabBarVisible: Bool {
        guard let top = paths[tab]?.last else { return true }
        if case .liveSession = top { return true }
        return false
    }

    var body: some View {
        VStack(spacing: 0) {
            // The system TabView, with its own bar hidden under SBTabBar: it keeps every tab's stack
            // and scroll position alive across switches, and only the visible tab is on screen for
            // VoiceOver, which tabs kept alive by hand in a ZStack couldn't guarantee.
            TabView(selection: $tab) {
                ForEach(SBTab.allCases, id: \.self) { item in
                    Tab(value: item) {
                        NavigationStack(path: path(for: item)) {
                            root(for: item)
                                .navigationDestination(for: AppRoute.self) { destination($0).sbPushTransition() }
                        }
                        .environment(\.navigate, NavigateAction { paths[item, default: []].append($0) })
                        .environment(\.showInPlan, ShowInPlanAction { showInPlan($0, from: item) })
                        .toolbarVisibility(.hidden, for: .tabBar)
                    } label: {
                        Text(item.title)
                    }
                }
            }
            if tabBarVisible {
                SBTabBar(selection: tabSelection)
            }
        }
        .ignoresSafeArea(.container, edges: tabBarVisible ? .bottom : [])
        .background(SBColor.bg.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .sensoryFeedback(.error, trigger: saveFailure.failureCount)
        .alert("Couldn’t save your changes", isPresented: $saveFailure.isPresenting) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your last change may not be kept. Free up space on your iPhone and try again.")
        }
    }

    /// Tapping the active tab again returns it to its root, as in iOS.
    private var tabSelection: Binding<SBTab> {
        Binding(
            get: { tab },
            set: { newTab in
                if newTab == tab { paths[newTab] = [] }
                tab = newTab
            }
        )
    }

    /// Pops the calling screen off its own stack, then shows Plan's root on `date`'s week.
    private func showInPlan(_ date: Date, from item: SBTab) {
        if paths[item]?.isEmpty == false { paths[item]?.removeLast() }
        if item != .plan { paths[.plan] = [] }
        planFocus = date
        tab = .plan
    }

    private func path(for item: SBTab) -> Binding<[AppRoute]> {
        Binding(
            get: { paths[item] ?? [] },
            set: { paths[item] = $0 }
        )
    }

    @ViewBuilder private func root(for item: SBTab) -> some View {
        switch item {
        case .home: HomeScreen()
        case .plan: PlanScreen(focus: $planFocus)
        case .coach: CoachScreen()
        case .settings: SettingsScreen()
        }
    }

    @ViewBuilder private func destination(_ route: AppRoute) -> some View {
        switch route {
        case .profile: ProfileScreen()
        case .exerciseLibrary: ExerciseLibraryScreen()
        case .exerciseEditor(let id): ExerciseEditorScreen(exerciseID: id)
        case .equipment: EquipmentScreen()
        case .workouts: WorkoutsScreen()
        case .workoutBuilder(let builder): WorkoutBuilderScreen(route: builder)
        case .planExercise(let day): PlanExerciseScreen(day: day)
        case .liveSession(let id): LiveSessionScreen(sessionID: id)
        case .coachSession(let id): CoachSessionScreen(conversationID: id)
        }
    }
}

// Keep the edge swipe-back gesture working while the system navigation bar is hidden
// (every screen draws its own header). Forms with unsaved changes turn it off with
// `swipeBackLocked(_:)`.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1 && !SwipeBackLock.isLocked
    }
}

/// Blocks the edge swipe-back while a form has unsaved changes, so leaving goes through Cancel
/// and its confirmation instead of silently discarding edits.
enum SwipeBackLock {
    static var isLocked = false
}

extension View {
    /// Locks swipe-back while `isLocked` is true and this view is on screen.
    func swipeBackLocked(_ isLocked: Bool) -> some View {
        onChange(of: isLocked, initial: true) { _, locked in SwipeBackLock.isLocked = locked }
            // Re-applied on return from a pushed picker, whose appearance cleared it.
            .onAppear { SwipeBackLock.isLocked = isLocked }
            .onDisappear { SwipeBackLock.isLocked = false }
    }
}

#if DEBUG
#Preview {
    ContentView()
        .modelContainer(SampleData.previewContainer())
        .environment(CoachService())
}
#endif
