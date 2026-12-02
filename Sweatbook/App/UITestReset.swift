#if DEBUG
import Foundation

/// Lets the UI tests reset the running app to a fresh launch state instead of relaunching it.
/// A relaunch costs XCTest about six seconds (terminate, automation session, idle), which was
/// most of every UI test. Darwin notifications cross from the test runner to the app on the
/// same simulator without a URL scheme or anything else that would ship.
enum UITestReset {
    /// Posted by the test runner; the app resets. Named per simulator, so parallel test runs on
    /// several simulators never reset each other's app.
    static let request = "com.boriskravchenko.Sweatbook.uitest.reset.\(simulator)"
    /// Posted by the app once the fresh state is on screen.
    static let done = "com.boriskravchenko.Sweatbook.uitest.reset.done.\(simulator)"
    /// Both the app and the test runner run inside the simulator and see its identifier.
    private static let simulator = ProcessInfo.processInfo.environment["SIMULATOR_UDID"] ?? "device"

    private static var handler: (() -> Void)?

    /// Calls `handler` on the main actor for every reset request. UI-testing launches only.
    static func observe(_ handler: @escaping () -> Void) {
        guard LaunchArgument.isUITesting, self.handler == nil else { return }
        self.handler = handler
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), nil,
            { _, _, _, _, _ in Task { @MainActor in UITestReset.handler?() } },
            request as CFString, nil, .deliverImmediately
        )
    }

    static func acknowledge() {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(done as CFString), nil, nil, true)
    }
}
#endif
