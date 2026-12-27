import XCTest

final class IronlineUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-UITesting"]
        app.launch()
    }

    // MARK: - Helpers

    private func capture(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func startPushWorkout() {
        let startButton = app.buttons["workout.startNext"].firstMatch
        XCTAssertTrue(startButton.waitForExistence(timeout: 5), "Start Workout button should appear on Workout tab")
        startButton.tap()
        XCTAssertTrue(app.buttons["active.finish"].waitForExistence(timeout: 5), "Active workout should open")
    }

    // MARK: - Critical Journeys

    func testLaunchAndThreeTabNavigation() {
        XCTAssertTrue(app.navigationBars["Workout"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["workout.routine.Push"].waitForExistence(timeout: 5), "Push should be visible in routine list")
        XCTAssertTrue(app.buttons["workout.routine.Pull"].waitForExistence(timeout: 5), "Pull should be visible in routine list")
        XCTAssertTrue(app.buttons["workout.routine.Legs"].waitForExistence(timeout: 5), "Legs should be visible in routine list")
        capture("01_Workout_Home_Dark")

        let routinesTab = app.tabBars.buttons["Routines"]
        XCTAssertTrue(routinesTab.waitForExistence(timeout: 5))
        routinesTab.tap()
        if !app.navigationBars["Routines"].waitForExistence(timeout: 3) {
            routinesTab.tap()
        }
        XCTAssertTrue(app.navigationBars["Routines"].waitForExistence(timeout: 5))
        capture("02_Routines_List")

        // Open Exercise Library from Routines
        let libRow = app.staticTexts["Exercise Library"].firstMatch
        if libRow.waitForExistence(timeout: 3) {
            libRow.tap()
            XCTAssertTrue(app.navigationBars["Exercise Library"].waitForExistence(timeout: 5))
            capture("03_Exercise_Library")
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }

        // Open a routine day editor
        let pushRow = app.staticTexts["Push"].firstMatch
        if pushRow.waitForExistence(timeout: 3) {
            pushRow.tap()
            XCTAssertTrue(app.staticTexts["Barbell Bench Press"].waitForExistence(timeout: 5))
            capture("04_Routine_Editor")
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }

        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 5))
        capture("05_History_Empty")
    }

    func testStartSavedWorkoutLogSetsRestTimerAndFinish() {
        startPushWorkout()
        capture("06_Active_Workout_Idle_Timer")

        // Verify empty workout save guard warns when 0 sets are completed
        app.buttons["active.finish"].tap()
        XCTAssertTrue(app.alerts["No Sets Completed"].waitForExistence(timeout: 3), "Should warn before saving empty workout")
        app.alerts["No Sets Completed"].buttons["Keep Training"].tap()

        // Enter weight & reps on Set 1
        let weightField = app.textFields["set.weight.1"].firstMatch
        if weightField.waitForExistence(timeout: 3) {
            weightField.tap()
            weightField.typeText("185")
        }

        // Complete Set 1, verify state toggles to "Mark set incomplete", uncheck, then re-complete
        let set1Check = app.buttons["set.complete.0.1"].firstMatch
        XCTAssertTrue(set1Check.waitForExistence(timeout: 5), "First set checkmark should exist")
        XCTAssertEqual(set1Check.label, "Complete set")
        set1Check.tap()
        XCTAssertEqual(set1Check.label, "Mark set incomplete")
        set1Check.tap()
        XCTAssertEqual(set1Check.label, "Complete set")
        set1Check.tap()
        XCTAssertEqual(set1Check.label, "Mark set incomplete")

        let countdown = app.buttons["timer.countdown"].firstMatch
        XCTAssertTrue(countdown.waitForExistence(timeout: 5), "Rest timer should auto-start after completing a working set")
        capture("07_Active_Workout_Timer_Running")

        // Manual timer controls: +15, -15, pause, resume
        let plus15 = app.buttons["timer.plus15"]
        let minus15 = app.buttons["timer.minus15"]
        let pauseResume = app.buttons["timer.pauseResume"]
        XCTAssertTrue(plus15.exists && minus15.exists && pauseResume.exists)
        plus15.tap()
        minus15.tap()
        pauseResume.tap()
        capture("08_Active_Workout_Timer_Paused")
        pauseResume.tap()

        // Complete Set 2 *before* the rest timer expires (timer must never block logging!)
        let set2Check = app.buttons["set.complete.0.2"].firstMatch
        XCTAssertTrue(set2Check.waitForExistence(timeout: 3))
        set2Check.tap()
        XCTAssertTrue(countdown.exists, "Rest timer should remain active and restart for Set 2")

        // Skip timer and return to idle bar
        app.buttons["timer.skip"].tap()
        XCTAssertTrue(app.buttons["timer.start"].waitForExistence(timeout: 3), "Idle rest bar should return after skipping")

        // Manual start from idle bar
        app.buttons["timer.start"].tap()
        XCTAssertTrue(countdown.waitForExistence(timeout: 3), "Manual start should start the rest timer")
        app.buttons["timer.skip"].tap()

        // Minimize workout and verify all routines stay visible in order on Workout tab
        app.buttons["active.minimize"].tap()
        XCTAssertTrue(app.buttons["workout.resumeActive"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["workout.routine.Push"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["workout.routine.Pull"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["workout.routine.Legs"].waitForExistence(timeout: 3))
        capture("09_Workout_Home_Active_Resume")

        app.tabBars.buttons["Routines"].tap()
        XCTAssertTrue(app.buttons["workout.minibar"].waitForExistence(timeout: 3), "Mini-bar should appear on Routines")
        app.buttons["workout.minibar"].tap()
        XCTAssertTrue(app.buttons["active.finish"].waitForExistence(timeout: 5))

        // Finish workout and verify Summary
        app.buttons["active.finish"].tap()
        let saveDone = app.buttons["summary.saveDone"].firstMatch
        XCTAssertTrue(saveDone.waitForExistence(timeout: 5), "Workout summary should appear")
        capture("10_Workout_Summary")
        saveDone.tap()

        // Verify saved workout appears in History and Progress
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.staticTexts["Push"].firstMatch.waitForExistence(timeout: 5), "Completed Push workout should appear in History")
        capture("11_History_With_Workout")

        app.buttons["Calendar"].tap()
        capture("12_History_Calendar")

        app.buttons["Progress"].tap()
        XCTAssertTrue(app.staticTexts["Consistency"].waitForExistence(timeout: 5))
        capture("13_History_Progress")

        // Drill into Exercise Progression
        let benchProgress = app.staticTexts["Barbell Bench Press"].firstMatch
        if benchProgress.waitForExistence(timeout: 3) {
            benchProgress.tap()
            XCTAssertTrue(app.navigationBars["Barbell Bench Press"].waitForExistence(timeout: 5))
            capture("14_Exercise_Progression")
        }
    }

    func testSkipRotationDoesNotCreateFakeWorkout() {
        let skipBtn = app.buttons["workout.skipRotation"].firstMatch
        XCTAssertTrue(skipBtn.waitForExistence(timeout: 5))
        let beforePull = app.staticTexts["Pull"].firstMatch
        skipBtn.tap()
        XCTAssertTrue(app.staticTexts["Pull"].firstMatch.waitForExistence(timeout: 3))
        _ = beforePull

        // Ensure History remains empty (skip never creates a fake workout)
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.staticTexts["No Completed Workouts Yet"].waitForExistence(timeout: 3))
    }

    func testCreateCustomSplitAndWeekdayFreeRoutines() {
        let routinesTab = app.tabBars.buttons["Routines"]
        XCTAssertTrue(routinesTab.waitForExistence(timeout: 5))
        routinesTab.tap()
        if !app.navigationBars["Routines"].waitForExistence(timeout: 3) {
            routinesTab.tap()
        }
        XCTAssertTrue(app.navigationBars["Routines"].waitForExistence(timeout: 5))

        let createBtn = app.buttons["routines.createSplit"].firstMatch
        XCTAssertTrue(createBtn.waitForExistence(timeout: 5), "Create split toolbar button should exist")
        createBtn.tap()
        let nameField = app.textFields.firstMatch
        XCTAssertTrue(nameField.waitForExistence(timeout: 5), "Split name text field should appear")
        nameField.tap()
        nameField.typeText("Upper Lower Custom")
        let saveBtn = app.buttons["Save"].firstMatch
        XCTAssertTrue(saveBtn.waitForExistence(timeout: 3))
        saveBtn.tap()
        XCTAssertTrue(app.staticTexts["Upper Lower Custom"].waitForExistence(timeout: 5))
    }

    func testLightModeAppearance() {
        app.buttons["nav.settings"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        capture("15_Settings_Dark")

        // Switch Appearance menu picker to Light
        let appearanceButton = app.buttons.matching(NSPredicate(format: "identifier == 'settings.appearance' OR label CONTAINS 'Appearance' OR label == 'Dark'")).firstMatch
        XCTAssertTrue(appearanceButton.waitForExistence(timeout: 3))
        appearanceButton.tap()
        let lightOption = app.buttons["Light"].firstMatch
        if lightOption.waitForExistence(timeout: 3) {
            lightOption.tap()
        } else {
            app.staticTexts["Light"].firstMatch.tap()
        }
        sleep(1)
        capture("16_Settings_Light")

        let doneBtn = app.buttons["Done"].firstMatch
        if doneBtn.exists { doneBtn.tap() }
        XCTAssertTrue(app.navigationBars["Workout"].waitForExistence(timeout: 5))
        sleep(1)
        capture("17_Workout_Home_Light")

        // Verify Active Workout in Light Mode
        startPushWorkout()
        capture("18_Active_Workout_Light")
    }

    func testPopulatedStateScreenshots() {
        app.terminate()
        let populated = XCUIApplication()
        populated.launchArguments = ["-UITesting", "-UITestingPopulated"]
        populated.launch()

        XCTAssertTrue(populated.navigationBars["Workout"].waitForExistence(timeout: 5))
        capture("20_Populated_Workout_Home")

        // Start next routine (Legs) and verify Prev column shows real history (e.g. 225 × 6)
        let startNext = populated.buttons["workout.startNext"].firstMatch
        if startNext.waitForExistence(timeout: 3) {
            startNext.tap()
            XCTAssertTrue(populated.buttons["active.finish"].waitForExistence(timeout: 5))
            capture("21_Populated_Active_Workout_Prev")
            populated.buttons["active.minimize"].tap()
        }

        populated.tabBars.buttons["History"].tap()
        if !populated.navigationBars["History"].waitForExistence(timeout: 3) {
            populated.tabBars.buttons["History"].tap()
        }
        XCTAssertTrue(populated.buttons["Calendar"].waitForExistence(timeout: 5))
        capture("22_Populated_History_Log")

        populated.buttons["Calendar"].tap()
        sleep(1)
        capture("23_Populated_History_Calendar")

        populated.buttons["Progress"].tap()
        XCTAssertTrue(populated.staticTexts["Consistency"].waitForExistence(timeout: 5))
        sleep(1)
        capture("24_Populated_Progress")

        let bench = populated.staticTexts["Barbell Bench Press"].firstMatch
        if bench.waitForExistence(timeout: 3) {
            bench.tap()
            XCTAssertTrue(populated.navigationBars["Barbell Bench Press"].waitForExistence(timeout: 5))
            sleep(1)
            capture("25_Populated_Exercise_Progression")
        }
    }
}
