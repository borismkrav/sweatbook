import XCTest

/// Sets that differ: a drop set built in the workout editor runs in the live session straight
/// after the set it drops from, with no rest between them.
final class SetPlanTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = .fresh(["-ui-testing"])
    }

    @MainActor func testADropSetBuiltInTheEditorFollowsWithoutRest() {
        app.buttons["Settings"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Workouts'")).firstMatch.tap()
        let lower = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lower body, Strength'")).firstMatch
        XCTAssertTrue(lower.exists(within: 2))
        lower.tap()

        let hipThrust = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Hip Thrust' AND NOT (identifier BEGINSWITH 'link-')")).firstMatch
        XCTAssertTrue(hipThrust.exists(within: 2))
        hipThrust.tap()
        let secondSet = app.buttons["Set 2"]
        XCTAssertTrue(secondSet.settles())
        secondSet.tap()
        let drop = app.buttons["Drop"]
        XCTAssertTrue(drop.settles())
        drop.tap()
        for _ in 0..<4 { app.buttons["Decrease Weight (lb)"].tap() }
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Save targets"].exists(within: 2))
        app.buttons["Save targets"].tap()
        XCTAssertTrue(app.buttons["Save targets"].disappears(within: 2), "Saving closes the targets")

        let link = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Link Back Squat with'")).firstMatch
        XCTAssertTrue(link.becomesHittable(within: 2), "A link joins Back Squat to the next row")
        link.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Unlink Back Squat and'")).firstMatch.settles(),
                      "The pair shows a link, with no superset label")
        app.buttons["Save"].tap()
        XCTAssertTrue(lower.exists(within: 2), "Save returns to the workouts")
        app.buttons["Back"].tap()

        XCTAssertTrue(app.buttons["Home"].exists(within: 2))
        app.buttons["Home"].tap()
        app.buttons["start-Lower body"].tap()
        XCTAssertTrue(app.staticTexts["Hip Thrust"].exists(within: 3))
        XCTAssertTrue(app.buttons["Log set"].settles())
        app.buttons["Log set"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Set 2, current'")).firstMatch.exists(within: 2)
            || app.otherElements.matching(NSPredicate(format: "label CONTAINS 'Set 2, current'")).firstMatch.exists(within: 2))
        XCTAssertFalse(app.buttons["Cancel rest"].exists, "A drop follows with no rest")
        app.buttons["Log set"].tap()
        XCTAssertTrue(app.buttons["Cancel rest"].exists(within: 2), "The rest comes after the drop")
    }

    /// Long press and drag reorders the exercises; the link between two rows makes a superset,
    /// which ends once something is dragged between them.
    @MainActor func testDraggingReordersAndSplitsASuperset() {
        app.buttons["Settings"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Workouts'")).firstMatch.tap()
        let lower = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lower body, Strength'")).firstMatch
        XCTAssertTrue(lower.exists(within: 2))
        lower.tap()

        let link = app.buttons["link-0"]
        XCTAssertTrue(link.exists(within: 2))
        XCTAssertTrue(link.label.hasPrefix("Link "), "Two free rows offer a link")
        link.tap()
        XCTAssertTrue(app.buttons["link-0"].label.hasPrefix("Unlink "), "Tapped, the rows are a superset")

        let secondName = name(of: row(numbered: "02").label)
        let thirdName = name(of: row(numbered: "03").label)
        row(numbered: "02").press(forDuration: 1, thenDragTo: row(numbered: "03"), withVelocity: .slow, thenHoldForDuration: 0.5)
        XCTAssertTrue(row(numbered: "02").label.contains(thirdName), "The rows swapped places")
        XCTAssertTrue(row(numbered: "03").label.contains(secondName))
        XCTAssertTrue(app.buttons["link-0"].label.hasPrefix("Link "), "Pulled apart, the superset ended")
    }

    /// Both exercises of a superset are on screen at once; logging the first moves to the second.
    @MainActor func testASupersetShowsBothExercisesInTheSession() {
        app.buttons["Settings"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Workouts'")).firstMatch.tap()
        let lower = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lower body, Strength'")).firstMatch
        XCTAssertTrue(lower.exists(within: 2))
        lower.tap()
        let link = app.buttons["link-0"]
        XCTAssertTrue(link.exists(within: 2))
        link.tap()
        app.buttons["Save"].tap()
        XCTAssertTrue(lower.exists(within: 2))
        app.buttons["Back"].tap()
        app.buttons["Home"].tap()
        app.buttons["start-Lower body"].tap()

        XCTAssertTrue(app.staticTexts["Hip Thrust"].exists(within: 3))
        XCTAssertTrue(app.buttons["Back Squat"].exists, "Its superset partner shows with it, tappable to make it current")
        XCTAssertFalse(app.staticTexts["Today"].exists)
        app.buttons["Log set"].tap()
        XCTAssertTrue(app.staticTexts["Exercise 2 of 6"].exists(within: 2), "Logging moves to the other exercise")
        XCTAssertFalse(app.buttons["Cancel rest"].exists, "No rest inside a round")
    }

    /// Linking two supersets asks which is meant; linking all makes a circuit, which the session
    /// runs one exercise at a time under its round.
    @MainActor func testLinkingTwoSupersetsAsksAndMakesACircuit() {
        app.buttons["Settings"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Workouts'")).firstMatch.tap()
        let lower = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lower body, Strength'")).firstMatch
        XCTAssertTrue(lower.exists(within: 2))
        lower.tap()

        XCTAssertTrue(app.buttons["link-0"].exists(within: 2))
        app.buttons["link-0"].tap()
        app.buttons["link-2"].tap()
        app.buttons["link-1"].tap()
        let circuit = app.buttons["Link all into circuit"]
        XCTAssertTrue(circuit.exists(within: 2), "Two supersets side by side: the app asks")
        XCTAssertTrue(app.buttons["Create superset"].exists)
        circuit.tap()
        XCTAssertTrue(row(numbered: "04").value as? String == "Circuit, 4 of 4", "All four are one circuit")

        app.buttons["Save"].tap()
        XCTAssertTrue(lower.exists(within: 2))
        app.buttons["Back"].tap()
        app.buttons["Home"].tap()
        app.buttons["start-Lower body"].tap()
        XCTAssertTrue(app.staticTexts["Circuit · round 1 of 4"].exists(within: 3)
            || app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Circuit · round 1'")).firstMatch.exists(within: 1),
                      "The circuit's round shows above the exercise")
        app.buttons["Log set"].tap()
        XCTAssertTrue(app.staticTexts["Exercise 2 of 6"].exists(within: 2), "Logging moves on round the circuit")
        XCTAssertFalse(app.buttons["Cancel rest"].exists, "No rest inside a round")
    }

    private func row(numbered number: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", number)).firstMatch
    }

    /// The exercise name in a row label like "03, Leg Press, Machine · Quads, 3×10".
    private func name(of label: String) -> String {
        label.split(separator: ",").dropFirst().first.map { $0.trimmingCharacters(in: .whitespaces) } ?? label
    }
}
