import XCTest

final class WorkoutUITests: XCTestCase {
    func testDurationAndRoundLabelsRemainVisibleWithValues() {
        let app = XCUIApplication()
        app.launchEnvironment["UI_TEST_TOKEN"] = UUID().uuidString
        app.launch()
        app.buttons["new-workout"].tap()

        let work = app.textFields["work-seconds"]
        let rest = app.textFields["rest-seconds"]
        let rounds = app.textFields["rounds"]
        let workLabel = app.staticTexts["work-label"]
        let restLabel = app.staticTexts["rest-label"]
        let roundsLabel = app.staticTexts["rounds-label"]
        let workUnit = app.buttons["work-unit"]
        let restUnit = app.buttons["rest-unit"]

        XCTAssertEqual(work.value as? String, "20")
        XCTAssertEqual(rest.value as? String, "10")
        XCTAssertEqual(rounds.value as? String, "8")
        for (element, text) in [(workLabel, "Trainieren"), (restLabel, "Pause"), (roundsLabel, "Runden"), (workUnit, "Sekunden"), (restUnit, "Sekunden")] {
            XCTAssertTrue(element.exists && element.isHittable, "\(text) should be visible")
            if element.exists && element.elementType == .staticText { XCTAssertEqual(element.label, text) }
        }
        guard workLabel.exists, restLabel.exists, roundsLabel.exists, workUnit.exists, restUnit.exists else { return }

        // The labels and units belong on the same row as their respective fields.
        for (label, field, unit) in [(workLabel, work, workUnit), (restLabel, rest, restUnit)] {
            XCTAssertLessThan(abs(label.frame.midY - field.frame.midY), 10)
            XCTAssertLessThan(abs(unit.frame.midY - field.frame.midY), 10)
            XCTAssertLessThan(label.frame.maxX, field.frame.maxX)
            XCTAssertGreaterThan(unit.frame.minX, field.frame.minX)
        }
        XCTAssertLessThan(abs(roundsLabel.frame.midY - rounds.frame.midY), 10)
        XCTAssertEqual(work.label, "Trainieren, Sekunden")
        XCTAssertEqual(rest.label, "Pause, Sekunden")
        XCTAssertEqual(rounds.label, "Runden")

        work.tap(); work.clearAndType("25")
        XCTAssertTrue(workLabel.isHittable && workUnit.isHittable)
        rest.tap(); rest.clearAndType("15")
        XCTAssertTrue(restLabel.isHittable && restUnit.isHittable)
        rounds.tap(); rounds.clearAndType("6")
        XCTAssertTrue(roundsLabel.isHittable)
        XCTAssertEqual(work.value as? String, "25")
        XCTAssertEqual(rest.value as? String, "15")
        XCTAssertEqual(rounds.value as? String, "6")
    }

    func testIndependentUnitsAndExistingWorkoutKeepsExactSeconds() {
        let app = XCUIApplication()
        app.launchEnvironment["UI_TEST_TOKEN"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        app.buttons["new-workout"].tap()
        app.textFields["workout-name"].tap()
        app.textFields["workout-name"].typeText("Einheiten")
        app.buttons["save-workout"].tap()
        XCTAssertTrue(app.buttons["edit-Einheiten"].waitForExistence(timeout: 5))
        app.buttons["edit-Einheiten"].tap()
        let work = app.textFields["work-seconds"]
        let rest = app.textFields["rest-seconds"]
        for _ in 0..<2 {
            app.buttons["work-unit"].tap()
            app.buttons["Minuten"].tap()
            XCTAssertEqual(work.value as? String, "0,33")
            XCTAssertEqual(rest.value as? String, "10")
            app.buttons["work-unit"].tap()
            app.buttons["Sekunden"].tap()
            XCTAssertEqual(work.value as? String, "20")
        }
        app.buttons["work-unit"].tap(); app.buttons["Minuten"].tap()
        app.buttons["rest-unit"].tap(); app.buttons["Minuten"].tap()
        XCTAssertEqual(rest.value as? String, "0,17")
        app.buttons["save-workout"].tap()
        XCTAssertTrue(app.buttons["edit-Einheiten"].waitForExistence(timeout: 5))
        app.buttons["edit-Einheiten"].tap()
        XCTAssertEqual(work.value as? String, "20")
        XCTAssertEqual(rest.value as? String, "10")
        app.buttons["work-unit"].tap(); app.buttons["Minuten"].tap()
        work.tap(); work.clearAndType("1,5")
        app.buttons["work-unit"].tap(); app.buttons["Sekunden"].tap()
        XCTAssertEqual(work.value as? String, "90")
        XCTAssertEqual(rest.value as? String, "10")
        app.buttons["work-unit"].tap(); app.buttons["Minuten"].tap()
        app.buttons["save-workout"].tap()
        XCTAssertTrue(app.buttons["edit-Einheiten"].waitForExistence(timeout: 5))
        app.buttons["edit-Einheiten"].tap()
        XCTAssertEqual(work.value as? String, "90")
        XCTAssertEqual(rest.value as? String, "10")
    }

    func testInvalidInputCannotBeSavedBySwitchingUnit() {
        let app = XCUIApplication()
        app.launchEnvironment["UI_TEST_TOKEN"] = UUID().uuidString
        app.launch()
        app.buttons["new-workout"].tap()
        app.textFields["workout-name"].tap(); app.textFields["workout-name"].typeText("Ungültig")
        let work = app.textFields["work-seconds"]
        work.tap(); work.clearAndType("0")
        app.buttons["work-unit"].tap(); app.buttons["Minuten"].tap()
        app.buttons["save-workout"].tap()
        XCTAssertTrue(app.staticTexts["validation-error"].exists)
        XCTAssertFalse(app.buttons["edit-Ungültig"].exists)
    }

    func testCreateEditDeleteAndValidation() {
        let app = XCUIApplication()
        app.launchEnvironment["UI_TEST_TOKEN"] = UUID().uuidString
        app.launch()
        app.buttons["new-workout"].tap()
        app.buttons["save-workout"].tap()
        XCTAssertTrue(app.staticTexts["validation-error"].exists)
        app.textFields["workout-name"].tap()
        app.textFields["workout-name"].typeText("Kraft")
        let work = app.textFields["work-seconds"]
        work.tap(); work.clearAndType("0")
        app.buttons["save-workout"].tap()
        XCTAssertTrue(app.staticTexts["validation-error"].exists)
        work.tap(); work.clearAndType("20")
        app.buttons["save-workout"].tap()
        XCTAssertTrue(app.buttons["edit-Kraft"].waitForExistence(timeout: 5))
        app.buttons["new-workout"].tap()
        app.textFields["workout-name"].tap(); app.textFields["workout-name"].typeText("Cardio")
        app.buttons["save-workout"].tap()
        app.buttons["edit-Kraft"].tap()
        let name = app.textFields["workout-name"]
        name.tap(); name.clearAndType("Kraft plus")
        app.buttons["save-workout"].tap()
        XCTAssertTrue(app.buttons["edit-Kraft plus"].waitForExistence(timeout: 5))
        app.buttons["edit-Cardio"].swipeLeft()
        app.buttons["Löschen"].tap()
        XCTAssertFalse(app.buttons["edit-Cardio"].exists)
        app.buttons["start-Kraft plus"].tap()
        // Echte Uhr: der 3-Sekunden-Countdown läuft von selbst ab.
        XCTAssertTrue(app.staticTexts["timer-countdown"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["timer-phase"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["timer-remaining"].exists)
        XCTAssertTrue(app.staticTexts["timer-round"].exists)
        XCTAssertTrue(app.staticTexts["timer-total"].exists)
        app.buttons["timer-toggle"].tap()
        XCTAssertEqual(app.buttons["timer-toggle"].label, "Fortsetzen")
        app.buttons["timer-toggle"].tap()
        app.buttons["timer-stop"].tap()
        XCTAssertTrue(app.buttons["edit-Kraft plus"].waitForExistence(timeout: 5))
    }

    func testTimerShowsUpdatedNumbersAndPauseFreezesDisplay() {
        let app = makeClockApp()
        createWorkout(in: app)
        startAfterCountdown(app, "Timerprobe")
        assertTimer(app, phase: "TRAINIEREN", time: "0:20", round: "Runde 1 von 8", total: "Gesamt: noch 3:50")
        app.buttons["test-clock-advance"].tap()
        assertTimer(app, phase: "TRAINIEREN", time: "0:10", round: "Runde 1 von 8", total: "Gesamt: noch 3:40")
        app.buttons["timer-toggle"].tap()
        app.buttons["test-clock-advance"].tap()
        assertTimer(app, phase: "TRAINIEREN", time: "0:10", round: "Runde 1 von 8", total: "Gesamt: noch 3:40")
        app.buttons["timer-toggle"].tap()
        app.buttons["test-clock-advance"].tap()
        assertTimer(app, phase: "PAUSE", time: "0:10", round: "Runde 1 von 8", total: "Gesamt: noch 3:30")
        app.buttons["timer-stop"].tap()
    }

    func testRecoveryHidesUncertainTimeUntilUserConfirmsCheckpoint() {
        let app = makeClockApp()
        createWorkout(in: app)
        startAfterCountdown(app, "Timerprobe")
        app.buttons["test-clock-advance"].tap()
        assertTimer(app, phase: "TRAINIEREN", time: "0:10", round: "Runde 1 von 8", total: "Gesamt: noch 3:40")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["Zeit ungewiss"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["timer-remaining"].exists)
        XCTAssertFalse(app.staticTexts["timer-phase"].exists)
        XCTAssertFalse(app.staticTexts["timer-total"].exists)
        XCTAssertTrue(app.buttons["Training beenden"].exists)
        app.buttons["recover-session"].tap()
        assertTimer(app, phase: "TRAINIEREN", time: "0:10", round: "Runde 1 von 8", total: "Gesamt: noch 3:40")
        app.buttons["test-clock-advance"].tap()
        assertTimer(app, phase: "PAUSE", time: "0:10", round: "Runde 1 von 8", total: "Gesamt: noch 3:30")
        app.buttons["timer-stop"].tap()
    }

    func testEditingExistingWorkoutShowsItsValuesAndTitle() {
        let app = XCUIApplication()
        app.launchEnvironment["UI_TEST_TOKEN"] = UUID().uuidString
        app.launch()
        app.buttons["new-workout"].tap()
        app.textFields["workout-name"].tap()
        app.textFields["workout-name"].typeText("Sprint")
        let work = app.textFields["work-seconds"]
        work.tap(); work.clearAndType("25")
        let rounds = app.textFields["rounds"]
        rounds.tap(); rounds.clearAndType("6")
        app.buttons["save-workout"].tap()
        XCTAssertTrue(app.buttons["edit-Sprint"].waitForExistence(timeout: 5))

        // Bearbeiten als erste Aktion nach einem frischen App-Start, wie beim Nutzer.
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["edit-Sprint"].waitForExistence(timeout: 5))
        app.buttons["edit-Sprint"].tap()
        XCTAssertTrue(app.navigationBars["Training bearbeiten"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars["Neues Training"].exists)
        XCTAssertEqual(app.textFields["workout-name"].value as? String, "Sprint")
        XCTAssertEqual(app.textFields["work-seconds"].value as? String, "25")
        XCTAssertEqual(app.textFields["rounds"].value as? String, "6")
    }

    func testCyclesAndRecoveryEditorKeepsValuesAndExactSeconds() {
        let app = XCUIApplication()
        app.launchEnvironment["UI_TEST_TOKEN"] = UUID().uuidString
        app.launchArguments += ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        app.buttons["new-workout"].tap()
        app.textFields["workout-name"].tap(); app.textFields["workout-name"].typeText("Zyklen")
        let cycles = app.textFields["cycles"]
        let recovery = app.textFields["recovery-seconds"]
        XCTAssertEqual(app.staticTexts["cycles-label"].label, "Zyklen")
        XCTAssertEqual(app.staticTexts["recovery-label"].label, "Erholungspause")
        XCTAssertEqual(cycles.value as? String, "1")
        XCTAssertEqual(recovery.value as? String, "60")
        XCTAssertTrue(app.buttons["recovery-unit"].label.hasPrefix("Einheit für Erholungspause"))
        XCTAssertFalse(recovery.isEnabled)
        XCTAssertFalse(app.buttons["recovery-unit"].isEnabled)
        cycles.tap(); cycles.clearAndType("2")
        XCTAssertEqual(cycles.value as? String, "2")
        XCTAssertTrue(recovery.waitFor(enabled: true))
        XCTAssertTrue(app.buttons["recovery-unit"].isEnabled)
        app.buttons["recovery-unit"].tap(); app.buttons["Minuten"].tap()
        XCTAssertEqual(recovery.value as? String, "1")
        keepScreenshot(app, "editor-zwei-zyklen")
        recovery.tap(); recovery.clearAndType("1,5")
        app.buttons["save-workout"].tap()
        XCTAssertTrue(app.buttons["edit-Zyklen"].waitForExistence(timeout: 5))
        app.buttons["edit-Zyklen"].tap()
        XCTAssertEqual(cycles.value as? String, "2")
        XCTAssertEqual(recovery.value as? String, "90")
        // Back to one cycle: recovery is greyed out but its value stays saved.
        cycles.tap(); cycles.clearAndType("1")
        XCTAssertTrue(recovery.waitFor(enabled: false))
        app.buttons["save-workout"].tap()
        XCTAssertTrue(app.buttons["edit-Zyklen"].waitForExistence(timeout: 5))
        app.buttons["edit-Zyklen"].tap()
        XCTAssertEqual(cycles.value as? String, "1")
        XCTAssertEqual(recovery.value as? String, "90")
    }

    func testTimerShowsCyclesAndRecovery() {
        let app = makeClockApp()
        app.buttons["new-workout"].tap()
        app.textFields["workout-name"].tap(); app.textFields["workout-name"].typeText("Zyklusprobe")
        let rounds = app.textFields["rounds"]
        rounds.tap(); rounds.clearAndType("1")
        let cycles = app.textFields["cycles"]
        cycles.tap(); cycles.clearAndType("2")
        let recovery = app.textFields["recovery-seconds"]
        recovery.tap(); recovery.clearAndType("30")
        app.buttons["save-workout"].tap()
        XCTAssertTrue(app.buttons["start-Zyklusprobe"].waitForExistence(timeout: 5))
        startAfterCountdown(app, "Zyklusprobe")
        assertTimer(app, phase: "TRAINIEREN", time: "0:20", round: "Runde 1 von 1", total: "Gesamt: noch 1:10")
        XCTAssertEqual(app.staticTexts["timer-cycle"].label, "Zyklus 1 von 2")
        app.buttons["test-clock-advance"].tap(); app.buttons["test-clock-advance"].tap()
        assertTimer(app, phase: "ERHOLUNG", time: "0:30", round: "Als Nächstes: Zyklus 2", total: "Gesamt: noch 0:50")
        keepScreenshot(app, "timer-erholung")
        XCTAssertEqual(app.staticTexts["timer-cycle"].label, "Zyklus 1 von 2")
        for _ in 0..<3 { app.buttons["test-clock-advance"].tap() }
        assertTimer(app, phase: "TRAINIEREN", time: "0:20", round: "Runde 1 von 1", total: "Gesamt: noch 0:20")
        XCTAssertEqual(app.staticTexts["timer-cycle"].label, "Zyklus 2 von 2")
        app.buttons["timer-stop"].tap()
    }

    func testSingleCycleShowsNoCycleOrRecovery() {
        let app = makeClockApp()
        createWorkout(in: app)
        startAfterCountdown(app, "Timerprobe")
        for _ in 0..<3 {
            XCTAssertTrue(app.staticTexts["timer-phase"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.staticTexts["timer-cycle"].exists)
            XCTAssertNotEqual(app.staticTexts["timer-phase"].label, "ERHOLUNG")
            XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] 'Erholung' OR label CONTAINS[c] 'Zyklus'")).firstMatch.exists)
            app.buttons["test-clock-advance"].tap()
        }
        app.buttons["timer-stop"].tap()
    }

    /// Startet ein Training und überspringt den (bei eingefrorener Testuhr
    /// stehenden) 3-Sekunden-Countdown, nachdem er sichtbar war.
    private func startAfterCountdown(_ app: XCUIApplication, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        app.buttons["start-\(name)"].tap()
        XCTAssertTrue(app.staticTexts["timer-countdown"].waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertEqual(app.staticTexts["timer-countdown"].label, "3", file: file, line: line)
        app.buttons["test-countdown-skip"].tap()
        XCTAssertFalse(app.staticTexts["timer-countdown"].waitForExistence(timeout: 1), file: file, line: line)
    }

    func testCountdownShowsBeforeStartAndCanBeCancelled() {
        let app = makeClockApp()
        createWorkout(in: app)
        app.buttons["start-Timerprobe"].tap()
        XCTAssertTrue(app.staticTexts["Gleich geht's los"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["timer-countdown"].label, "3")
        XCTAssertFalse(app.staticTexts["timer-remaining"].exists)
        XCTAssertFalse(app.buttons["timer-toggle"].exists)
        keepScreenshot(app, "countdown")
        app.buttons["timer-countdown-cancel"].tap()
        XCTAssertTrue(app.buttons["start-Timerprobe"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["timer-countdown"].exists)
        // Abgebrochen heißt: auch nach Neustart keine Sitzung.
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons["start-Timerprobe"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Zeit ungewiss"].exists)
    }

    // MARK: Health hint (DEBUG fake keeper via UI_TEST_HEALTH)

    private let deniedHint = "Ohne Health-Freigabe läuft der Timer nur, solange die App geöffnet ist."

    private func makeHealthApp(_ mode: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["UI_TEST_TOKEN"] = UUID().uuidString
        app.launchEnvironment["UI_TEST_CLOCK"] = "1"
        app.launchEnvironment["UI_TEST_HEALTH"] = mode
        app.launch()
        return app
    }

    private func dismissAlert(_ app: XCUIApplication, showing text: String, file: StaticString = #filePath, line: UInt = #line) {
        let alert = app.alerts["Hinweis"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "Alert for \(text)", file: file, line: line)
        XCTAssertTrue(alert.staticTexts[text].waitForExistence(timeout: 2), "Text \(text)", file: file, line: line)
        keepScreenshot(app, text)
        alert.buttons["OK"].tap()
    }

    func testDeniedHealthHintAppearsOnceAndCanBeDismissed() {
        let app = makeHealthApp("denied")
        createWorkout(in: app)
        app.buttons["start-Timerprobe"].tap()
        dismissAlert(app, showing: deniedHint)
        XCTAssertFalse(app.alerts["Hinweis"].waitForExistence(timeout: 2), "Hint does not come back")
        XCTAssertTrue(app.staticTexts["timer-countdown"].exists, "Training starts anyway")
        app.buttons["test-countdown-skip"].tap()
        XCTAssertTrue(app.staticTexts["timer-phase"].waitForExistence(timeout: 5))
        app.buttons["timer-stop"].tap()
        XCTAssertTrue(app.buttons["start-Timerprobe"].waitForExistence(timeout: 5))
        app.buttons["start-Timerprobe"].tap()
        XCTAssertTrue(app.staticTexts["timer-countdown"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts["Hinweis"].waitForExistence(timeout: 2), "Hint only once per app run")
    }

    func testHealthHintFollowsAnotherOpenMessage() {
        let app = makeHealthApp("denied-after-message")
        createWorkout(in: app)
        app.buttons["start-Timerprobe"].tap()
        dismissAlert(app, showing: "Testmeldung")
        dismissAlert(app, showing: deniedHint)
        XCTAssertFalse(app.alerts["Hinweis"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["timer-countdown"].exists)
    }

    private func keepScreenshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func makeClockApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["UI_TEST_TOKEN"] = UUID().uuidString
        app.launchEnvironment["UI_TEST_CLOCK"] = "1"
        app.launch()
        return app
    }

    private func createWorkout(in app: XCUIApplication) {
        app.buttons["new-workout"].tap()
        app.textFields["workout-name"].tap()
        app.textFields["workout-name"].typeText("Timerprobe")
        app.buttons["save-workout"].tap()
        XCTAssertTrue(app.buttons["start-Timerprobe"].waitForExistence(timeout: 5))
    }

    private func assertTimer(_ app: XCUIApplication, phase: String, time: String, round: String, total: String, file: StaticString = #filePath, line: UInt = #line) {
        let phaseText = app.staticTexts["timer-phase"]
        let remaining = app.staticTexts["timer-remaining"]
        XCTAssertTrue(phaseText.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertEqual(phaseText.label, phase, file: file, line: line)
        XCTAssertEqual(remaining.value as? String, time, file: file, line: line)
        XCTAssertEqual(app.staticTexts["timer-round"].label, round, file: file, line: line)
        XCTAssertEqual(app.staticTexts["timer-total"].label, total, file: file, line: line)
    }
}

private extension XCUIElement {
    func waitFor(enabled: Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == %@", NSNumber(value: enabled)), object: self)
        return XCTWaiter().wait(for: [expectation], timeout: 5) == .completed
    }
    func clearAndType(_ text: String) {
        let old = (value as? String) ?? ""
        typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + text)
    }
}
