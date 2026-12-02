import XCTest

/// One-off workouts from a Coach-tab draft: start without saving, then save (or not) on the way out.
/// Coach answers with a canned draft ("Quick legs"); nothing touches the network.
final class OneOffWorkoutTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = .fresh(["-ui-testing", "-ui-testing-coach"])
    }

    @MainActor func testStartingACoachDraftAndSavingItOnFinish() {
        startDraft()
        app.buttons["Log set"].tap()
        app.buttons["End workout"].tap()
        app.buttons["Finish workout"].tap()

        let save = app.alerts.buttons["Save workout"]
        XCTAssertTrue(save.exists(within: 3), "An unsaved one-off asks to be saved on Finish")
        save.tap()

        // End returns to the Coach conversation (the previous screen); go back to the tabs.
        XCTAssertTrue(app.buttons["Start"].exists(within: 3))
        swipeBack()
        XCTAssertTrue(app.buttons["Settings"].exists(within: 3))
        app.buttons["Settings"].tap()
        let workouts = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Workouts'")).firstMatch
        XCTAssertTrue(workouts.exists(within: 3))
        workouts.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Quick legs, Strength'")).firstMatch
            .exists(within: 3))
    }

    @MainActor func testDontSaveKeepsItSavableFromHome() {
        startDraft()
        app.buttons["Log set"].tap()
        app.buttons["End workout"].tap()
        app.buttons["Finish workout"].tap()
        let dontSave = app.alerts.buttons["Don’t save"]
        XCTAssertTrue(dontSave.exists(within: 3))
        dontSave.tap()
        XCTAssertTrue(app.buttons["Start"].exists(within: 3))

        // Back in the conversation; return to Home, where the done one-off offers Save.
        swipeBack()
        app.buttons["Home"].tap()
        let save = app.buttons["Save workout"]
        XCTAssertTrue(save.exists(within: 3))
        save.tap()
        XCTAssertTrue(save.disappears(within: 1))
    }

    @MainActor func testDiscardingAOneOffReturnsSafely() {
        startDraft()
        app.buttons["Begin workout"].tap()
        app.buttons["End workout"].tap()
        app.buttons["Discard workout"].tap()
        XCTAssertTrue(app.buttons["Start"].exists(within: 3), "Discard returns to the conversation")
        swipeBack()
        XCTAssertTrue(app.buttons["Plan"].exists(within: 3))
    }

    // MARK: Helpers

    /// Asks Coach for a workout from the Coach tab and starts the draft it proposes.
    private func startDraft() {
        app.buttons["Coach"].tap()
        let field = app.textFields["Ask Coach"]
        XCTAssertTrue(field.exists(within: 5))
        field.tap()
        field.typeText("Legs, 30 minutes")
        app.buttons["Ask"].tap()
        XCTAssertTrue(app.staticTexts["Quick legs"].exists(within: 5))
        XCTAssertTrue(app.buttons["Start"].settles())
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["stopwatch-toggle"].exists(within: 3), "Start opens the live session")
    }

    /// Starts exactly on the screen edge: a drag that begins even a few points in is read as
    /// a content swipe, not the system back gesture.
    private func swipeBack() {
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
        edge.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
    }
}
