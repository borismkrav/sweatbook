import XCTest

/// Navigation rules from DESIGN.md §8 and the critical paths: start a workout, log a set, end it.
/// Runs on an in-memory sample store with canned Coach replies (`-ui-testing`).
final class NavigationTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = .fresh(["-ui-testing"])
    }

    // MARK: Live session

    @MainActor func testStartLogSetAndFinishWorkout() {
        let tabBarItem = app.buttons["Plan"]
        XCTAssertTrue(tabBarItem.exists(within: 5))

        app.buttons["start-Lower body"].tap()
        XCTAssertTrue(app.staticTexts["Hip Thrust"].exists(within: 3))
        XCTAssertTrue(tabBarItem.exists, "Live session keeps the tab bar")

        app.buttons["Log set"].tap()
        XCTAssertTrue(app.buttons["Cancel rest"].exists(within: 2), "Logging a set starts the rest timer")
        XCTAssertTrue(app.buttons["Pause workout"].exists, "Logging a set begins the stopwatch")

        app.buttons["End workout"].tap()
        app.buttons["Finish workout"].tap()
        XCTAssertTrue(tabBarItem.exists(within: 3), "End returns to the previous screen")
        XCTAssertFalse(app.buttons["start-Lower body"].exists, "A finished workout no longer offers Start")
    }

    @MainActor func testLeavingASessionKeepsItResumable() {
        app.buttons["start-Lower body"].tap()
        XCTAssertTrue(app.buttons["Begin workout"].exists(within: 3))
        app.buttons["Begin workout"].tap()
        swipeBack()
        XCTAssertTrue(app.buttons["Resume workout"].exists(within: 3))
    }

    @MainActor func testBackLeavesTheSessionRunning() {
        app.buttons["start-Lower body"].tap()
        let toggle = app.buttons["stopwatch-toggle"]
        XCTAssertTrue(toggle.exists(within: 3))
        toggle.tap()
        app.buttons["Back"].tap()

        let resume = app.buttons["Resume workout"]
        XCTAssertTrue(resume.exists(within: 3), "Back returns to Home with the session still in progress")
        app.buttons["Plan"].tap()
        app.buttons["Home"].tap()
        resume.tap()
        XCTAssertTrue(toggle.exists(within: 3))
        XCTAssertEqual(toggle.label, "Pause workout", "The stopwatch kept running while away")
    }

    @MainActor func testClosingAnUntouchedSessionKeepsNothing() {
        app.buttons["start-Lower body"].tap()
        XCTAssertTrue(app.buttons["End workout"].exists(within: 3))
        app.buttons["End workout"].tap()
        XCTAssertTrue(app.buttons["start-Lower body"].exists(within: 3), "Nothing to confirm or resume")
        XCTAssertFalse(app.buttons["Resume workout"].exists)
    }

    @MainActor func testSwipingAPlanRowDeletesOnlyThatSession() {
        app.buttons["Plan"].tap()
        app.buttons["Next week"].tap()
        let row = app.buttons["plan-Mobility flow"]
        XCTAssertTrue(row.exists(within: 3))
        row.swipeLeft()
        app.buttons["Delete"].tap()

        let deleteOne = app.buttons["Delete this session"]
        XCTAssertTrue(deleteOne.exists(within: 2), "A repeating workout asks which sessions to delete")
        XCTAssertTrue(app.buttons["Delete all future sessions"].exists)
        deleteOne.tap()
        XCTAssertTrue(row.disappears(within: 3))
        XCTAssertTrue(app.staticTexts["Next week"].exists, "Deleting doesn't change the week")

        app.buttons["Next week"].tap()
        XCTAssertTrue(row.exists(within: 3), "Later weeks keep the session")
    }

    @MainActor func testSwipingTheTitlePagesWeeks() {
        app.buttons["Plan"].tap()
        let title = app.staticTexts["This week"]
        XCTAssertTrue(title.exists(within: 3))
        title.swipeLeft()
        XCTAssertTrue(app.staticTexts["Next week"].exists(within: 2))
    }

    @MainActor func testPlanRowOpensTheWorkoutAndTheStopwatchPauses() {
        app.buttons["Plan"].tap()
        let row = app.buttons["plan-Lower body"].firstMatch
        XCTAssertTrue(row.exists(within: 3))
        XCTAssertFalse(app.buttons["Begin"].exists, "Plan has no Begin button")
        row.tap()

        let toggle = app.buttons["stopwatch-toggle"]
        XCTAssertTrue(toggle.exists(within: 3))
        XCTAssertEqual(toggle.label, "Begin workout")
        toggle.tap()
        XCTAssertEqual(toggle.label, "Pause workout")
        toggle.tap()
        XCTAssertEqual(toggle.label, "Resume workout")
    }

    @MainActor func testBuildingFromAPlanDayStartsWithThatDayChosen() {
        app.buttons["Plan"].tap()
        let restDays = app.buttons.matching(NSPredicate(format: "label ENDSWITH ', rest'"))
        XCTAssertTrue(restDays.firstMatch.exists(within: 3))
        restDays.allElementsBoundByIndex.last?.tap()
        let build = app.buttons["Build a new workout"]
        waitForSheet(build)
        build.tap()

        let chooseDate = app.buttons["Choose date"]
        XCTAssertTrue(chooseDate.exists(within: 2))
        XCTAssertFalse((chooseDate.value as? String ?? "").isEmpty, "The planner's day arrives chosen")
        XCTAssertFalse(app.buttons["Plan it"].isEnabled, "Still needs a name and an exercise")

        app.buttons["Cancel"].tap()
        XCTAssertFalse(app.buttons["Discard changes"].exists(within: 1), "An untouched form leaves without asking")
        XCTAssertTrue(restDays.firstMatch.exists(within: 2))
    }

    @MainActor func testPlanningASingleExerciseOnARestDay() {
        app.buttons["Plan"].tap()
        let restDays = app.buttons.matching(NSPredicate(format: "label ENDSWITH ', rest'"))
        XCTAssertTrue(restDays.firstMatch.exists(within: 3))
        restDays.allElementsBoundByIndex.last?.tap()
        let addExercise = app.buttons["Add a single exercise"]
        waitForSheet(addExercise)
        addExercise.tap()

        pickExercise("Elliptical")

        let row = app.buttons["plan-Elliptical"]
        XCTAssertTrue(row.exists(within: 3), "Back on Plan with the exercise on that day")
        XCTAssertTrue(row.label.contains("Cardio"), "The row shows its type, not an exercise count")
        XCTAssertFalse(row.label.contains("30:00"), "Nothing done yet, so no time")
    }

    @MainActor func testHomeShowsASingleExerciseLikePlan() {
        app.buttons["Plan"].tap()
        app.buttons["Add to plan"].tap()
        app.buttons["Single exercise"].tap()
        pickExercise("Elliptical")
        let planIt = app.buttons["Plan it"]
        waitForSheet(planIt)
        planIt.tap()
        XCTAssertTrue(app.buttons["plan-Elliptical"].exists(within: 3))

        app.buttons["Home"].tap()
        XCTAssertTrue(app.buttons["start-Elliptical"].exists(within: 3))
        XCTAssertTrue(app.staticTexts["Cardio"].exists, "Same subtext as its Plan row")
        let count = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '1 exercise'")).firstMatch
        XCTAssertFalse(count.exists, "One exercise isn't a workout, so no count")
    }

    @MainActor func testASingleCardioExerciseIsTimedWithoutSets() {
        app.buttons["Plan"].tap()
        app.buttons["Add to plan"].tap()
        app.buttons["Single exercise"].tap()
        pickExercise("Elliptical")
        let planIt = app.buttons["Plan it"]
        waitForSheet(planIt)
        planIt.tap()

        let row = app.buttons["plan-Elliptical"]
        XCTAssertTrue(row.exists(within: 3))
        row.tap()

        let begin = app.buttons["Begin workout"]
        XCTAssertTrue(begin.exists(within: 3))
        XCTAssertFalse(app.buttons["Log set"].exists, "One continuous effort, no sets")
        XCTAssertFalse(app.buttons["Add set"].exists)
        begin.tap()
        XCTAssertTrue(app.buttons["Pause workout"].exists(within: 2))
        let ticked = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'effort-clock' AND value BEGINSWITH '1 second'")).firstMatch
        XCTAssertTrue(ticked.exists(within: 3), "The clock runs")

        app.buttons["Finish workout"].tap()
        XCTAssertTrue(row.exists(within: 3), "Finish returns straight to Plan")
        XCTAssertFalse(app.buttons["Don’t save"].exists, "A single exercise isn't a workout, so nothing asks to save it")
        XCTAssertTrue(row.label.contains("Cardio · 00:0"), "The row shows the time done: \(row.label)")
    }

    @MainActor func testTypingACardioTimeOffersFinish() {
        app.buttons["Plan"].tap()
        app.buttons["Add to plan"].tap()
        app.buttons["Single exercise"].tap()
        pickExercise("Elliptical")
        let planIt = app.buttons["Plan it"]
        waitForSheet(planIt)
        planIt.tap()
        let row = app.buttons["plan-Elliptical"]
        XCTAssertTrue(row.exists(within: 3))
        row.tap()

        XCTAssertTrue(app.buttons["Begin workout"].exists(within: 3))
        app.descendants(matching: .any)["effort-clock"].firstMatch.tap()
        let field = app.textFields["time-entry"]
        XCTAssertTrue(field.exists(within: 2))
        field.typeText("45")
        app.buttons["Set time"].tap()
        XCTAssertTrue(field.disappears(within: 2))

        XCTAssertTrue(app.buttons["Finish workout"].exists(within: 2), "A typed time can be finished")
        XCTAssertFalse(app.buttons["Begin workout"].exists)
        XCTAssertTrue(app.buttons["Resume workout"].exists, "Timing can still carry on from the typed time")
        let typed = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'effort-clock' AND value BEGINSWITH '45 seconds'")).firstMatch
        XCTAssertTrue(typed.exists(within: 2), "The clock shows the typed time")
    }

    @MainActor func testAPlannedSingleExerciseEditsItsTargetsInPlace() {
        app.buttons["Plan"].tap()
        app.buttons["Add to plan"].tap()
        app.buttons["Single exercise"].tap()
        pickExercise("Run")
        let planIt = app.buttons["Plan it"]
        waitForSheet(planIt)
        planIt.tap()

        let row = app.buttons["plan-Run"]
        XCTAssertTrue(row.exists(within: 3))
        row.press(forDuration: 1)
        let edit = app.buttons["Edit targets"]
        XCTAssertTrue(edit.exists(within: 2), "A single exercise edits its targets, not a workout")
        XCTAssertFalse(app.buttons["Save to my workouts"].exists, "A single exercise is never saved as a workout")
        edit.tap()

        let save = app.buttons["Save targets"]
        waitForSheet(save)
        save.tap()
        XCTAssertTrue(save.disappears(within: 2))
        XCTAssertTrue(row.exists, "Still on Plan, not in Build workout")
    }

    @MainActor func testAddToPlanPlansASingleExerciseOnAChosenDate() {
        app.buttons["Plan"].tap()
        app.buttons["Add to plan"].tap()
        app.buttons["Single exercise"].tap()

        pickExercise("Run")
        let planIt = app.buttons["Plan it"]
        waitForSheet(planIt)
        planIt.tap()

        XCTAssertTrue(app.buttons["plan-Run"].exists(within: 3), "Plan shows the week it landed on")
    }

    private func pickExercise(_ name: String) {
        let search = app.textFields["Search exercises"]
        XCTAssertTrue(search.exists(within: 2))
        search.tap()
        search.typeText(name)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(name),")).firstMatch.tap()
    }

    @MainActor func testADoneWorkoutOpensForReviewFromHomeAndPlan() {
        finishLowerBody()

        let card = app.buttons["open-Lower body"]
        XCTAssertTrue(card.exists(within: 3), "A done card on Home opens its session")
        card.tap()
        XCTAssertTrue(app.staticTexts["Hip Thrust"].exists(within: 3))
        XCTAssertFalse(app.buttons["stopwatch-toggle"].exists, "A finished session has no stopwatch to run")
        XCTAssertFalse(app.buttons["Log set"].exists, "Nothing more is logged in a finished session")
        XCTAssertTrue(app.buttons["Next exercise"].exists)
        app.buttons["Back"].tap()
        XCTAssertTrue(card.exists(within: 3), "Back returns to Home")

        app.buttons["Plan"].tap()
        let row = app.buttons["plan-Lower body"].firstMatch
        XCTAssertTrue(row.exists(within: 3))
        XCTAssertEqual(row.value as? String, "Done")
        row.tap()
        XCTAssertTrue(app.staticTexts["Hip Thrust"].exists(within: 3), "A done Plan row opens its session")
        swipeBack()
        XCTAssertTrue(row.exists(within: 3), "Back returns to Plan")
    }

    @MainActor func testDeletingASessionKeepsTheSavedWorkout() {
        finishLowerBody()
        app.buttons["open-Lower body"].tap()
        let delete = app.buttons["delete-workout"]
        XCTAssertTrue(delete.exists(within: 3))
        delete.tap()
        XCTAssertTrue(app.buttons["Delete from saved workouts"].exists(within: 2), "A saved workout offers both")
        app.buttons["Delete this session"].tap()
        XCTAssertTrue(app.buttons["start-Lower body"].exists(within: 3), "The workout is planned again for today")
    }

    @MainActor func testDeletingFromSavedWorkoutsMidSessionRemovesItFromTheDay() {
        app.buttons["start-Lower body"].tap()
        XCTAssertTrue(app.buttons["Begin workout"].exists(within: 3))
        app.buttons["Begin workout"].tap()
        app.buttons["End workout"].tap()
        let fromSaved = app.buttons["Delete from saved workouts"]
        XCTAssertTrue(fromSaved.exists(within: 2))
        fromSaved.tap()
        XCTAssertTrue(app.buttons["Plan"].exists(within: 3), "Deleting returns to the previous screen")
        XCTAssertFalse(app.buttons["start-Lower body"].exists)
        XCTAssertFalse(app.buttons["Resume workout"].exists)
    }

    /// Starts today's Lower body, logs one set and finishes it, back on Home.
    private func finishLowerBody() {
        app.buttons["start-Lower body"].tap()
        XCTAssertTrue(app.buttons["Log set"].exists(within: 3))
        app.buttons["Log set"].tap()
        app.buttons["End workout"].tap()
        app.buttons["Finish workout"].tap()
        XCTAssertTrue(app.buttons["Plan"].exists(within: 3))
    }

    @MainActor func testManualRestStartsAndCancels() {
        app.buttons["start-Lower body"].tap()
        let start = app.buttons["Start rest"]
        XCTAssertTrue(start.exists(within: 3))
        start.tap()
        let cancel = app.buttons["Cancel rest"]
        XCTAssertTrue(cancel.exists(within: 2))
        cancel.tap()
        XCTAssertTrue(start.exists(within: 2))
    }

    @MainActor func testTappingTheWeightTypesANewOne() {
        app.buttons["start-Lower body"].tap()
        let stepper = app.otherElements["Weight"]
        XCTAssertTrue(stepper.exists(within: 3))
        stepper.tap()
        let field = app.textFields["weight-entry"]
        XCTAssertTrue(field.exists(within: 2))
        field.typeText("142.5")
        app.buttons["Set weight"].tap()
        XCTAssertTrue(field.disappears(within: 2))
        XCTAssertTrue((stepper.value as? String)?.hasPrefix("142.5") == true, "The typed weight replaces the old one")
    }

    @MainActor func testTypingALoggedSetsWeightReturnsToItsEditSheet() {
        app.buttons["start-Lower body"].tap()
        XCTAssertTrue(app.buttons["Log set"].exists(within: 3))
        app.buttons["Log set"].tap()
        let set1 = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Set 1,'")).firstMatch
        XCTAssertTrue(set1.exists(within: 2))
        set1.tap()
        let stepper = app.otherElements.matching(NSPredicate(format: "label BEGINSWITH 'Weight ('")).firstMatch
        waitForSheet(stepper)
        stepper.tap()
        let field = app.textFields["weight-entry"]
        XCTAssertTrue(field.exists(within: 2))
        field.typeText("142.5")
        app.buttons["Set weight"].tap()
        XCTAssertTrue(field.disappears(within: 2))
        XCTAssertTrue(stepper.exists(within: 2), "Setting the weight returns to the set's edit sheet")
        XCTAssertTrue((stepper.value as? String)?.hasPrefix("142.5") == true, "The typed weight replaces the logged one")
    }

    @MainActor func testRemoveSetTakesAwayAnUpcomingSet() {
        app.buttons["start-Lower body"].tap()
        let set3 = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Set 3,'")).firstMatch
        XCTAssertTrue(set3.exists(within: 3))
        app.buttons["Remove set"].tap()
        XCTAssertTrue(set3.disappears(within: 1))
        app.buttons["Add set"].tap()
        XCTAssertTrue(set3.exists(within: 2))
    }

    @MainActor func testPickingAnExerciseFromTheListGoesToIt() {
        app.buttons["start-Lower body"].tap()
        let next = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Up next'")).firstMatch
        XCTAssertTrue(next.exists(within: 3))
        next.tap()
        let fourth = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '04'")).firstMatch
        waitForSheet(fourth)
        fourth.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Exercise 4 of 6'")).firstMatch
            .exists(within: 2), "The tapped exercise opens, not the next unfinished one")
    }

    @MainActor func testDraggingAnExerciseInTheListReordersTheSession() {
        app.buttons["start-Lower body"].tap()
        let next = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Up next'")).firstMatch
        XCTAssertTrue(next.exists(within: 3))
        next.tap()
        let first = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '01'")).firstMatch
        let fourth = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '04'")).firstMatch
        waitForSheet(fourth)
        let moved = fourth.label.replacingOccurrences(of: "04, ", with: "")
        fourth.press(forDuration: 1, thenDragTo: first)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "01, \(moved)")).firstMatch
            .exists(within: 2), "The dragged exercise is first")
        first.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Exercise 1 of 6'")).firstMatch
            .exists(within: 2))
    }

    @MainActor func testAddingAnExerciseMidSessionAddsItStraightAway() {
        app.buttons["start-Lower body"].tap()
        let next = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Up next'")).firstMatch
        XCTAssertTrue(next.exists(within: 3))
        next.tap()
        waitForSheet(app.buttons["Add exercise"])
        app.buttons["Add exercise"].tap()
        let leg = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add '")).firstMatch
        XCTAssertTrue(leg.exists(within: 2))
        leg.tap()
        XCTAssertFalse(app.buttons["This session only"].exists, "Nothing to choose: it joins the workout")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Exercise 7 of 7'")).firstMatch
            .exists(within: 2))
    }

    // MARK: Library

    @MainActor func testWorkoutEditorCancelReturnsToTheList() {
        app.buttons["Settings"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Workouts'")).firstMatch.tap()
        let lower = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lower body, Strength'")).firstMatch
        XCTAssertTrue(lower.exists(within: 2))
        lower.tap()
        XCTAssertTrue(app.textFields["Workout name"].exists(within: 2))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(lower.exists(within: 2), "Cancel on an unchanged form returns without asking")
    }

    @MainActor func testTypingATimeTargetReturnsToTheTargets() {
        app.buttons["Settings"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Workouts'")).firstMatch.tap()
        let mobility = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mobility flow'")).firstMatch
        XCTAssertTrue(mobility.exists(within: 2))
        mobility.tap()
        let stretch = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Couch Stretch' AND NOT (identifier BEGINSWITH 'link-')")).firstMatch
        XCTAssertTrue(stretch.exists(within: 2))
        stretch.tap()
        let time = app.otherElements["Time"]
        waitForSheet(time)
        time.tap()
        let field = app.textFields["time-entry"]
        XCTAssertTrue(field.exists(within: 2))
        field.typeText("4500")
        app.buttons["Set time"].tap()
        XCTAssertTrue(field.disappears(within: 2))
        XCTAssertTrue(time.exists(within: 2), "Setting the time returns to the targets")
        XCTAssertEqual(time.value as? String, "45:00", "Digits fill a time from the right")
    }

    @MainActor func testNewWorkoutRowOpensTheEditor() {
        app.buttons["Settings"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Workouts'")).firstMatch.tap()
        let newWorkout = app.buttons["New workout"]
        XCTAssertTrue(newWorkout.exists(within: 2))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.lifetime = .keepAlways
        add(screenshot)
        newWorkout.tap()
        XCTAssertTrue(app.textFields["Workout name"].exists(within: 2))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(newWorkout.exists(within: 2), "Cancel on an unchanged form returns to Workouts")
    }

    @MainActor func testPlanningACompleteWorkoutOpensPlanOnThatWeek() {
        app.buttons["Settings"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Workouts'")).firstMatch.tap()
        let lower = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lower body, Strength'")).firstMatch
        XCTAssertTrue(lower.exists(within: 2))
        lower.tap()
        XCTAssertTrue(app.buttons["Save"].exists(within: 2), "A saved workout with no day chosen saves in place")
        let planIt = app.buttons["Plan it"]
        XCTAssertFalse(planIt.exists)
        app.buttons["Choose date"].tap()

        let nextWeek = Calendar.current.date(byAdding: .day, value: 7, to: .now) ?? .now
        let day = app.buttons.matching(NSPredicate(
            format: "label CONTAINS %@", nextWeek.formatted(.dateTime.month(.wide).day()))).firstMatch
        let nextMonth = app.buttons["Next month"]
        waitForSheet(nextMonth)
        if !day.exists(within: 1) { nextMonth.tap() }
        XCTAssertTrue(day.exists(within: 2))
        day.tap()

        XCTAssertTrue(day.disappears(within: 2), "Tapping a day chooses it and closes the calendar")
        XCTAssertTrue(planIt.isEnabled)
        XCTAssertTrue(app.buttons["Choose date"].becomesHittable(within: 2), "The calendar sheet has slid away")
        app.swipeUp()
        XCTAssertTrue(planIt.becomesHittable(within: 2), "Plan it ends the form")
        planIt.tap()

        XCTAssertTrue(app.staticTexts["Next week"].exists(within: 3), "Plan opens on the planned day's week")
        XCTAssertTrue(app.buttons["Back to today"].exists)
    }

    @MainActor func testDraggingAWorkoutOntoAFolderMovesIt() {
        app.buttons["Settings"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Workouts'")).firstMatch.tap()
        let mobility = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mobility flow, Mobility'")).firstMatch
        let running = app.buttons["Collapse Running"]
        let noFolder = app.buttons["Collapse No folder"]
        XCTAssertTrue(mobility.exists(within: 2))
        XCTAssertTrue(noFolder.exists, "Mobility flow starts in No folder")

        mobility.press(forDuration: 1, thenDragTo: running, withVelocity: .slow, thenHoldForDuration: 0.5)

        XCTAssertTrue(noFolder.waitForNonExistence(timeout: 2), "No folder hides once its only workout moves out")
        XCTAssertTrue(mobility.exists)
    }

    @MainActor func testDraggingAWorkoutWithinAFolderReordersIt() {
        openWorkouts()
        let lower = workoutRow("Lower body")
        let upper = workoutRow("Upper push")
        XCTAssertTrue(upper.exists(within: 2))
        XCTAssertLessThan(lower.frame.minY, upper.frame.minY, "A folder starts alphabetical")

        upper.press(forDuration: 1, thenDragTo: lower, withVelocity: .slow, thenHoldForDuration: 0.5)

        XCTAssertTrue(upper.settles())
        XCTAssertLessThan(upper.frame.minY, lower.frame.minY, "The dragged workout takes the place it was dropped on")
    }

    @MainActor func testDraggingAWorkoutIntoAnotherFolderPutsItFirst() {
        openWorkouts()
        let tempo = workoutRow("Tempo run")
        let lower = workoutRow("Lower body")
        let upper = workoutRow("Upper push")
        XCTAssertTrue(tempo.exists(within: 2))

        tempo.press(forDuration: 1, thenDragTo: upper, withVelocity: .slow, thenHoldForDuration: 0.5)

        XCTAssertTrue(tempo.settles())
        XCTAssertLessThan(tempo.frame.minY, lower.frame.minY, "It lands at the top of Gym days, wherever it was dropped")
        XCTAssertTrue(app.buttons["Collapse Gym days"].value as? String == "3 items")
    }

    private func workoutRow(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(name), ")).firstMatch
    }

    @MainActor func testRenamingAFolderFromItsActionsButton() {
        openWorkouts()
        app.buttons["Running actions"].tap()
        app.buttons["Rename"].tap()
        let field = app.textFields["Folder name"]
        XCTAssertTrue(field.exists(within: 2))
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "Running".count) + "Long runs")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Collapse Long runs"].exists(within: 2))
        XCTAssertFalse(app.buttons["Collapse Running"].exists)
    }

    @MainActor func testDeletingAFolderMovesItsWorkoutsToNoFolder() {
        openWorkouts()
        let tempo = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tempo run'")).firstMatch
        XCTAssertTrue(tempo.exists(within: 2))
        app.buttons["Running actions"].tap()
        app.buttons["Delete folder"].tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Delete folder'")).firstMatch
        XCTAssertTrue(confirm.exists(within: 2), "Deleting a folder asks first")
        confirm.tap()
        XCTAssertTrue(app.buttons["Collapse Running"].disappears(within: 2))
        XCTAssertTrue(tempo.exists, "The folder's workouts stay, in No folder")
    }

    private func openWorkouts() {
        app.buttons["Settings"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Workouts'")).firstMatch.tap()
    }

    @MainActor func testSwitchingTabsKeepsEachStack() {
        app.buttons["Settings"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Exercises'")).firstMatch.tap()
        XCTAssertTrue(app.textFields["Search exercises"].exists(within: 2))
        swipeBack()
        app.buttons["Plan"].tap()
        XCTAssertTrue(app.staticTexts["This week"].exists(within: 2))
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Exercises'")).firstMatch.exists(within: 2))
    }

    @MainActor func testEdgeSwipeGoesBackFromProfile() {
        app.buttons["Settings"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Edit profile'")).firstMatch.tap()
        XCTAssertTrue(app.textFields["Name"].exists(within: 2))
        swipeBack()
        XCTAssertTrue(app.buttons["Settings"].exists(within: 2))
    }

    @MainActor func testPickingAMuscleGroupChipClosesTheSheet() {
        app.buttons["Settings"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Exercises'")).firstMatch.tap()
        app.buttons["New exercise"].firstMatch.tap()
        app.buttons["Choose a muscle group"].tap()
        let chip = app.buttons["Side delts"]
        XCTAssertTrue(chip.settles(), "The sheet has finished sliding up")
        chip.tap()
        XCTAssertTrue(app.buttons["Done"].disappears(within: 2), "Picking a group closes the sheet")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Side delts'")).firstMatch.exists(within: 2),
                      "The row shows the picked group")
        XCTAssertFalse(app.buttons["Choose a muscle group"].exists)
    }

    // MARK: Equipment

    @MainActor func testAddingEquipmentFromTheCatalogReturnsToTheList() {
        app.buttons["Settings"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Equipment'")).firstMatch.tap()
        app.buttons["Add equipment"].tap()

        let search = app.textFields["Search equipment"]
        XCTAssertTrue(search.exists(within: 2))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Dumbbells'")).firstMatch.exists(within: 2))
        search.tap()
        search.typeText("kettle")
        app.buttons["Kettlebell"].tap()
        app.buttons["Clear search"].tap()
        search.typeText("rope")
        app.buttons["Jump rope"].tap()
        app.buttons["Add 2 items"].tap()

        XCTAssertTrue(app.switches["Kettlebell"].exists(within: 2))
        XCTAssertTrue(app.switches["Jump rope"].exists)
        XCTAssertFalse(search.exists)
    }

    @MainActor func testEquipmentFoldersCollapseAndRowsSwipeToDelete() {
        app.buttons["Settings"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Equipment'")).firstMatch.tap()

        let dumbbells = app.switches["Dumbbells"]
        let barbell = app.switches["Barbell + plates"]
        XCTAssertTrue(dumbbells.exists(within: 2))

        app.buttons["Collapse Free weights"].tap()
        XCTAssertTrue(dumbbells.disappears(within: 2), "A collapsed folder hides its rows")
        XCTAssertTrue(app.switches["Leg press"].exists, "Other folders stay open")
        app.buttons["Expand Free weights"].tap()
        XCTAssertTrue(dumbbells.exists(within: 2))

        dumbbells.swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["Delete Dumbbells?"].exists(within: 2), "Deleting asks first")
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(dumbbells.disappears(within: 2))
        XCTAssertTrue(barbell.exists)
    }

    @MainActor func testNewEquipmentFromTheCatalogAddsItWithThePicks() {
        app.buttons["Settings"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Equipment'")).firstMatch.tap()
        app.buttons["Add equipment"].tap()
        app.buttons["Kettlebell"].tap()

        let search = app.textFields["Search equipment"]
        search.tap()
        search.typeText("Trampoline")
        app.buttons.matching(NSPredicate(format: "label == 'New equipment'")).element(boundBy: 1).tap()

        let other = app.buttons["Other"]
        XCTAssertTrue(app.textFields["Name"].settles())
        // Swipe inside the sheet: the middle of the screen is the scrim above it.
        XCTAssertTrue(other.scrolledIntoView(swiping: app.buttons["Machines"]))
        other.tap()
        app.buttons["Save"].tap()

        XCTAssertTrue(app.switches["Trampoline"].exists(within: 2))
        XCTAssertTrue(app.switches["Kettlebell"].exists)
    }

    // MARK: Coach

    @MainActor func testAskCoachWithoutAKeyExplainsWhatToDo() {
        app.buttons["Coach"].tap()
        let field = app.textFields["Ask Coach"]
        XCTAssertTrue(field.exists(within: 3))
        field.tap()
        field.typeText("Quick upper body, 30 min")
        app.buttons["Ask"].tap()
        XCTAssertTrue(app.staticTexts["No Bedrock API key is set."].exists(within: 5))
    }

    @MainActor func testMissingKeyNoticeOpensTheKeySheet() {
        app.buttons["Coach"].tap()
        let addKey = app.buttons["Add API key"]
        XCTAssertTrue(addKey.exists(within: 3), "Without a key, Coach offers to add one")
        addKey.tap()
        XCTAssertTrue(app.staticTexts["API key"].exists(within: 2), "The key sheet opens in place")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(addKey.exists(within: 2), "Cancel returns to Coach")
    }

    // MARK: Tabs

    @MainActor func testOnlyTheVisibleTabIsExposedToAccessibility() {
        XCTAssertTrue(app.buttons["Plan"].exists(within: 5))
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.textFields["Ask Coach"].disappears(within: 2), "Coach behind another tab stays hidden")
        XCTAssertFalse(app.buttons["Add to plan"].exists, "Plan behind another tab stays hidden")
        app.buttons["Plan"].tap()
        XCTAssertTrue(app.buttons["Add to plan"].exists(within: 2))
    }

    // MARK: Helpers

    /// Starts exactly on the screen edge: a drag that begins even a few points in is read as
    /// a content swipe, not the system back gesture.
    private func swipeBack() {
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
        edge.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
    }

    /// Sheets slide up; tapping during the slide can hit the wrong control.
    private func waitForSheet(_ anchor: XCUIElement) {
        XCTAssertTrue(anchor.exists(within: 2))
        var last = anchor.frame
        for _ in 0..<20 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            if anchor.frame == last { return }
            last = anchor.frame
        }
    }
}
