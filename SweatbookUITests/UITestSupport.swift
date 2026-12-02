import XCTest

extension XCUIApplication {
    /// The app in the state a fresh launch with `arguments` starts in.
    ///
    /// A relaunch costs XCTest about six seconds, most of a typical UI test, so an app already
    /// running with the same arguments is reset in place instead: it rebuilds its sample store and
    /// every view, then confirms. Anything else (first test, other arguments, a crash, no
    /// confirmation) falls back to a real launch.
    static func fresh(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        if app.state == .runningForeground, AppReset.runningArguments == arguments, AppReset.reset() {
            return app
        }
        app.launch()
        AppReset.runningArguments = arguments
        return app
    }
}

/// The runner's half of the app's `UITestReset`: the two talk over Darwin notifications.
private enum AppReset {
    /// Must match `UITestReset` in the app, including the per-simulator suffix.
    static let request = "com.boriskravchenko.Sweatbook.uitest.reset.\(simulator)"
    static let done = "com.boriskravchenko.Sweatbook.uitest.reset.done.\(simulator)"
    private static let simulator = ProcessInfo.processInfo.environment["SIMULATOR_UDID"] ?? "device"

    /// What the running app was launched with; one runner process runs its tests in order.
    static var runningArguments: [String]?
    private static var isObserving = false
    private static var confirmed = false

    /// Asks the app to reset and waits for it to confirm.
    static func reset(timeout: TimeInterval = 5) -> Bool {
        observeConfirmation()
        confirmed = false
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterPostNotification(center, CFNotificationName(request as CFString), nil, nil, true)
        let deadline = Date.now.addingTimeInterval(timeout)
        while !confirmed, Date.now < deadline {
            RunLoop.current.run(until: Date.now.addingTimeInterval(0.05))
        }
        return confirmed
    }

    private static func observeConfirmation() {
        guard !isObserving else { return }
        isObserving = true
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), nil,
            { _, _, _, _, _ in MainActor.assumeIsolated { AppReset.confirmed = true } },
            done as CFString, nil, .deliverImmediately
        )
    }
}

extension XCUIElement {
    /// Like `waitForExistence(timeout:)`, but checks right away and then every tenth of a second.
    /// XCTest's own wait first looks after a full second, even when the element is already
    /// there, which added a second to almost every step of the UI suite.
    func exists(within timeout: TimeInterval) -> Bool {
        let deadline = Date.now.addingTimeInterval(timeout)
        while true {
            if exists { return true }
            if Date.now >= deadline { return false }
            RunLoop.current.run(until: Date.now.addingTimeInterval(0.1))
        }
    }

    /// Waits for the element to go away, returning as soon as it has. `XCTAssertFalse` on
    /// `exists(within:)` would wait out the whole timeout every time the check passes.
    func disappears(within timeout: TimeInterval) -> Bool {
        let deadline = Date.now.addingTimeInterval(timeout)
        while true {
            if !exists { return true }
            if Date.now >= deadline { return false }
            RunLoop.current.run(until: Date.now.addingTimeInterval(0.1))
        }
    }

    /// Waits until a tap would reach the element: sheets slide out before their cover goes, and
    /// a tap meanwhile lands on the closing sheet instead.
    func becomesHittable(within timeout: TimeInterval) -> Bool {
        let deadline = Date.now.addingTimeInterval(timeout)
        while true {
            if exists && isHittable { return true }
            if Date.now >= deadline { return false }
            RunLoop.current.run(until: Date.now.addingTimeInterval(0.1))
        }
    }

    /// Swipes `container` up until a tap would reach the element, for content below the fold on
    /// a short iPhone. A List only creates its rows as they scroll into view, so they don't exist
    /// before then.
    func scrolledIntoView(swiping container: XCUIElement, attempts: Int = 5) -> Bool {
        for _ in 0..<attempts {
            if exists && isHittable { return true }
            container.swipeUp(velocity: .slow)
        }
        return exists && isHittable
    }

    /// Waits for the element to appear and stop moving, for controls that arrive with content
    /// still settling (a sheet sliding up, a streamed reply being replaced by the final one).
    /// A tap mid-change can land on a view that is about to go away.
    func settles(within timeout: TimeInterval = 3) -> Bool {
        guard exists(within: timeout) else { return false }
        let deadline = Date.now.addingTimeInterval(timeout)
        var last = frame
        while Date.now < deadline {
            RunLoop.current.run(until: Date.now.addingTimeInterval(0.15))
            guard exists else { continue }
            if frame == last { return true }
            last = frame
        }
        return false
    }
}
