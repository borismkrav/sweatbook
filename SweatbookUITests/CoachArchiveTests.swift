import XCTest

/// Archiving Coach conversations from History with the system gestures: swipe left, or long-press.
/// Coach answers with canned replies; nothing touches the network.
final class CoachArchiveTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = .fresh(["-ui-testing", "-ui-testing-coach"])
    }

    @MainActor func testSwipeLeftArchivesAConversation() {
        let row = startConversation("Swipe test")
        row.swipeLeft()
        let archive = app.buttons["Archive"]
        XCTAssertTrue(archive.exists(within: 3), "Swiping left reveals Archive")
        archive.tap()
        XCTAssertTrue(row.disappears(within: 2), "An archived conversation leaves History")
    }

    @MainActor func testLongPressOffersArchive() {
        let row = startConversation("Hold test")
        row.press(forDuration: 1)
        let archive = app.buttons["Archive"]
        XCTAssertTrue(archive.exists(within: 3))
        XCTAssertFalse(app.buttons["Delete"].exists, "A chat with answers is archived, never deleted")
        archive.tap()
        XCTAssertTrue(row.disappears(within: 2))
    }

    @MainActor func testShowArchivedRevealsArchivedChatsAndUnarchiveRestoresThem() {
        let row = startConversation("Restore test")
        row.swipeLeft()
        app.buttons["Archive"].tap()
        XCTAssertTrue(row.disappears(within: 2))

        let toggle = app.switches["Show archived"]
        XCTAssertTrue(toggle.exists(within: 3), "The toggle appears once something is archived")
        toggle.tap()
        XCTAssertTrue(row.exists(within: 3) || row.scrolledIntoView(swiping: app), "Archived chats show when the toggle is on")

        row.swipeLeft()
        app.buttons["Unarchive"].tap()
        XCTAssertTrue(toggle.disappears(within: 2), "With nothing archived the toggle goes away")
        XCTAssertTrue(row.exists, "The chat is back in History")
    }

    @MainActor func testHistoryGroupCollapsesAndExpands() {
        let row = startConversation("Collapse test")
        app.buttons["Collapse Today"].tap()
        XCTAssertTrue(row.disappears(within: 2), "A collapsed group hides its conversations")
        app.buttons["Expand Today"].tap()
        XCTAssertTrue(row.exists(within: 2), "Expanding the group shows them again")
    }

    /// Asks Coach from the Coach tab, returns to History, and gives back the new row.
    @MainActor private func startConversation(_ text: String) -> XCUIElement {
        app.startCoachConversation(text)
    }
}

/// The no-key case runs on its own launch arguments, in its own class so the app launched for
/// the archive tests is reset between them rather than relaunched.
final class CoachWithoutKeyTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = .fresh(["-ui-testing"])
    }

    /// Without an API key the chat never gets an answer, so there's nothing to archive: it deletes.
    @MainActor func testEmptyConversationDeletesInsteadOfArchiving() {
        let row = app.startCoachConversation("No key test")
        row.swipeLeft()
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.exists(within: 3), "Swiping an empty chat reveals Delete")
        XCTAssertFalse(app.buttons["Archive"].exists)
        delete.tap()
        XCTAssertTrue(row.disappears(within: 2), "Deleted without asking, since nothing is lost")
    }
}

private extension XCUIApplication {
    /// Asks Coach from the Coach tab, returns to History, and gives back the new row.
    @MainActor func startCoachConversation(_ text: String) -> XCUIElement {
        buttons["Coach"].tap()
        let field = textFields["Ask Coach"]
        XCTAssertTrue(field.exists(within: 3))
        field.tap()
        field.typeText(text)
        buttons["Ask"].tap()
        XCTAssertTrue(buttons["Back"].exists(within: 3))
        buttons["Back"].tap()
        XCTAssertFalse(keyboards.firstMatch.exists, "The keyboard stays away after asking")
        let row = buttons.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
        XCTAssertTrue(row.exists(within: 3) || row.scrolledIntoView(swiping: self), "The new conversation is in History")
        return row
    }
}
