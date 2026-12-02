import XCTest

/// Screenshot tour for the `/qa-test` skill. Copied into SweatbookUITests/ for one test run,
/// then deleted; it is not part of the app's own test suite.
///
/// It walks every tab (and the live session, if a start button exists) under the settings an App
/// Review or accessibility pass would try, and attaches a screenshot of each screen. It never
/// asserts on content, so a changed screen can't fail the run; a missing tab bar is reported as
/// an attachment note instead.
final class QATourTests: XCTestCase {
    private struct Configuration {
        let name: String
        let launchArguments: [String]
        let appearance: XCUIDevice.Appearance
        let orientation: UIDeviceOrientation
    }

    private let configurations: [Configuration] = [
        .init(name: "light", launchArguments: [], appearance: .light, orientation: .portrait),
        .init(name: "dark", launchArguments: [], appearance: .dark, orientation: .portrait),
        .init(
            name: "ax-xxxl",
            launchArguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"],
            appearance: .light,
            orientation: .portrait
        ),
        .init(name: "landscape", launchArguments: [], appearance: .light, orientation: .landscapeLeft)
    ]

    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        XCUIDevice.shared.appearance = .light
        super.tearDown()
    }

    @MainActor func testScreenshotTour() {
        for configuration in configurations {
            XCTContext.runActivity(named: "Tour: \(configuration.name)") { _ in
                tour(configuration)
            }
        }
    }

    // MARK: Tour

    @MainActor private func tour(_ configuration: Configuration) {
        XCUIDevice.shared.appearance = configuration.appearance
        XCUIDevice.shared.orientation = .portrait

        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"] + configuration.launchArguments
        app.launch()
        XCUIDevice.shared.orientation = configuration.orientation
        _ = app.wait(for: .runningForeground, timeout: 5)

        attach(app, "\(configuration.name)-00-launch")

        for (index, label) in tabLabels(in: app).enumerated() {
            let tab = tabButton(label, in: app)
            guard tab.waitForExistence(timeout: 2) else {
                note("\(configuration.name): tab \"\(label)\" not found.")
                continue
            }
            tab.tap()
            attach(app, "\(configuration.name)-\(String(format: "%02d", index + 1))-tab-\(label)")
            audit(app, screen: "\(configuration.name) / \(label)")
            app.swipeUp()
            attach(app, "\(configuration.name)-\(String(format: "%02d", index + 1))-tab-\(label)-scrolled")
            app.swipeDown()
        }

        // Relaunch so the start button is back on the first screen, as in NavigationTests.
        app.terminate()
        app.launch()
        XCUIDevice.shared.orientation = configuration.orientation
        let start = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'start-'")).firstMatch
        if start.waitForExistence(timeout: 3), start.isHittable {
            start.tap()
            sleep(1)
            attach(app, "\(configuration.name)-90-live-session")
            audit(app, screen: "\(configuration.name) / live session")
        } else {
            note("\(configuration.name): no start-workout button found; live session not captured.")
        }

        app.terminate()
    }

    // MARK: Tabs

    /// The app draws its own tab bar (`SBTabBar`) from plain buttons, so `app.tabBars` is empty.
    /// Use a system tab bar if one appears; otherwise the `SBTab` titles. Keep this list in sync.
    private static let appTabTitles = ["Home", "Plan", "Coach", "Settings"]

    @MainActor private func tabLabels(in app: XCUIApplication) -> [String] {
        let systemTabs = app.tabBars.firstMatch.buttons
        let labels = (0..<systemTabs.count).map { systemTabs.element(boundBy: $0).label }
        return labels.isEmpty ? Self.appTabTitles : labels
    }

    @MainActor private func tabButton(_ label: String, in app: XCUIApplication) -> XCUIElement {
        let systemTab = app.tabBars.firstMatch.buttons[label]
        return systemTab.exists ? systemTab : app.buttons[label].firstMatch
    }

    // MARK: Accessibility audit

    /// Runs the system accessibility audit (contrast, hit regions, labels, Dynamic Type clipping,
    /// traits) and records every issue as a note instead of failing, so the reviewer sees them all.
    @MainActor private func audit(_ app: XCUIApplication, screen: String) {
        var issues: [String] = []
        do {
            try app.performAccessibilityAudit { issue in
                let element = issue.element
                    .map { "\($0.elementType) \"\($0.label)\" id=\($0.identifier)" } ?? "no element"
                issues.append("[\(screen)] \(issue.compactDescription): \(element). \(issue.detailedDescription)")
                return true
            }
        } catch {
            issues.append("[\(screen)] Audit could not run: \(error.localizedDescription)")
        }
        if !issues.isEmpty {
            note(issues.joined(separator: "\n"), name: "a11y-audit")
        }
    }

    // MARK: Attachments

    @MainActor private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func note(_ text: String, name: String = "note") {
        let attachment = XCTAttachment(string: text)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
