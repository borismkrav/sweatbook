import XCTest

/// 14 Profile: body details are typed, saved and shown again when the profile reopens.
final class ProfileTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = .fresh(["-ui-testing"])
    }

    @MainActor func testBodyDetailsAreSavedAndShownAgain() {
        openProfile()
        attachScreenshot("Profile, empty body details")

        app.buttons["Male"].tap()
        type("38", into: app.textFields["Age in years"])
        type("5", into: app.textFields["Height, feet"])
        type("11", into: app.textFields["Height, inches"])
        type("185", into: app.textFields["Weight in lb"])
        attachScreenshot("Profile, filled")

        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Settings"].exists(within: 2), "Save returns to Settings")

        openProfile()
        XCTAssertEqual(app.textFields["Age in years"].value as? String, "38")
        XCTAssertTrue(app.buttons["Male"].isSelected)
        XCTAssertEqual(app.textFields["Height, feet"].value as? String, "5")
        XCTAssertEqual(app.textFields["Height, inches"].value as? String, "11")
        XCTAssertEqual(app.textFields["Weight in lb"].value as? String, "185")
    }

    @MainActor func testImplausibleAgeHoldsSave() {
        openProfile()
        type("4", into: app.textFields["Age in years"])
        XCTAssertTrue(app.staticTexts["Check your age"].exists(within: 2))
        XCTAssertFalse(app.buttons["Save"].isEnabled)
    }

    // MARK: Helpers

    private func openProfile() {
        app.buttons["Settings"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Edit profile'")).firstMatch.tap()
        XCTAssertTrue(app.textFields["Name"].exists(within: 2))
    }

    private func type(_ text: String, into field: XCUIElement) {
        field.tap()
        field.typeText(text)
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
