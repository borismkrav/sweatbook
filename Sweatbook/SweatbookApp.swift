import SwiftData
import SwiftUI

@main
struct SweatbookApp: App {
    @State private var storage: Storage?
    @State private var coach = CoachService.forLaunch()
    /// Changes when the UI tests reset the app, rebuilding every view from a fresh launch state.
    @State private var launchID = UUID()

    init() {
        #if DEBUG
        // XCUITest waits for the app to go idle after every action, so each push, sheet and press
        // animation is dead time in the UI tests. They check behavior, not motion.
        if LaunchArgument.isUITesting { UIView.setAnimationsEnabled(false) }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            Group {
                switch storage {
                case nil:
                    LaunchScreen()
                case .ready(let container)?:
                    ContentView()
                        .modelContainer(container)
                        .environment(coach)
                        #if DEBUG
                        // Confirm the reset only once real content is up, not the launch screen.
                        .onAppear { if LaunchArgument.isUITesting { UITestReset.acknowledge() } }
                        #endif
                case .failed(let message)?:
                    StorageErrorScreen(message: message) { storage = nil }
                }
            }
            .task(id: storage == nil) {
                // Let the first frame draw before the store opens, so the mark is already moving.
                await Task.yield()
                guard storage == nil else { return }
                let clock = ContinuousClock()
                let started = clock.now
                let opened = await Storage.open()
                #if DEBUG
                if !LaunchArgument.isUITesting { try? await clock.sleep(until: started + .seconds(SBThinkingMark.cycle)) }
                #else
                try? await clock.sleep(until: started + .seconds(SBThinkingMark.cycle))
                #endif
                storage = opened
            }
            #if DEBUG
            .id(launchID)
            .transaction { transaction in
                if LaunchArgument.isUITesting {
                    transaction.animation = nil
                    transaction.disablesAnimations = true
                }
            }
            .task { UITestReset.observe(resetForNextTest) }
            #endif
        }
    }

    #if DEBUG
    /// Back to the state a fresh UI-testing launch starts in: a new sample store, a new Coach and
    /// new views, so no screen, sheet or tab carries over from the previous test.
    private func resetForNextTest() {
        storage = nil
        coach = CoachService.forLaunch()
        launchID = UUID()
    }
    #endif
}

/// Shown while the store opens: the brand mark animating exactly as it does while Coach thinks.
struct LaunchScreen: View {
    var body: some View {
        SBThinkingMark(size: SBSize.Circle.avatarLarge)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(SBColor.bg)
            .preferredColorScheme(.dark)
    }
}

#Preview("Launch") {
    LaunchScreen()
}

/// The app's store, or why it couldn't be opened.
enum Storage {
    case ready(ModelContainer)
    case failed(String)

    static func open() async -> Storage {
        do {
            #if DEBUG
            if LaunchArgument.isUITesting {
                let container = try Persistence.makeInMemoryContainer()
                try SampleData.insert(into: container.mainContext)
                return .ready(container)
            }
            #endif
            return .ready(try await Persistence.makeContainer())
        } catch {
            return .failed(error.localizedDescription)
        }
    }
}

/// Launch arguments the UI tests pass.
enum LaunchArgument {
    /// Use an in-memory store filled with sample data, and never touch the network.
    static let uiTesting = "-ui-testing"
    /// With `uiTesting`: Coach has a test key and canned replies that draft a workout.
    static let uiTestingCoach = "-ui-testing-coach"

    static let isUITesting = ProcessInfo.processInfo.arguments.contains(uiTesting)
}

/// Shown when the store can't be opened, instead of crashing.
struct StorageErrorScreen: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        SBScreen(scrolls: false) {
            SBHeader("Sweatbook")
        } content: {
            VStack(alignment: .leading, spacing: SBSpace.s16) {
                Text("Your training data couldn’t be opened.").sbText(.title)
                    .accessibilityAddTraits(.isHeader)
                Text(message).sbText(.bodySmall)
                Text("Nothing has been deleted. Try again, and if it keeps happening, restart your iPhone.")
                    .sbText(.body)
                Button("Try again", action: retry)
                    .buttonStyle(.sbPrimary)
                    .padding(.top, SBSpace.s8)
            }
            .padding(.top, SBLayout.headerGap)
        }
        .preferredColorScheme(.dark)
    }
}

#Preview("Storage error") {
    StorageErrorScreen(message: "The file couldn’t be opened.") {}
}
