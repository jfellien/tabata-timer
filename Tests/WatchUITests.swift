import XCTest

final class WatchUITests: XCTestCase {
    func testUnknownHasNoTrainingControls() {
        let app = launch("unknown")
        XCTAssertTrue(app.staticTexts["Status unbekannt"].waitForExistence(timeout: 10))
        assertDisplayOnly(app)
    }
    func testConnectedStatusOnlyShowsPhaseWithoutSignal() {
        let app = launch("connected")
        XCTAssertTrue(app.staticTexts["Training läuft"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Aktueller Stand"].exists)
        XCTAssertTrue(app.staticTexts["Trainieren · Runde 1"].exists)
        XCTAssertEqual(app.staticTexts["watch-test-output-count"].label, "Signale: 0")
        assertDisplayOnly(app)
    }
    func testCycleIsShownInDetail() {
        let app = launch("cycles")
        XCTAssertTrue(app.staticTexts["Training läuft"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Trainieren · Runde 1 · Zyklus 1 von 2"].exists)
        assertDisplayOnly(app)
        app.terminate()
        let recovery = launch("recovery")
        XCTAssertTrue(recovery.staticTexts["Erholung · nach Zyklus 1 von 2"].waitForExistence(timeout: 10))
        assertDisplayOnly(recovery)
    }
    func testDisconnectedAndRestartAreNotPresentedAsCurrent() {
        for fixture in ["disconnected", "restart"] {
            let app = launch(fixture)
            let certainty = fixture == "restart" ? "Stand unsicher" : "Zuletzt bekannt"
            XCTAssertTrue(app.staticTexts[certainty].waitForExistence(timeout: 10))
            XCTAssertFalse(app.staticTexts["Training läuft"].exists)
            if fixture == "restart" {
                let remedy = app.staticTexts["Schließe die Watch-App und öffne sie neu. Prüfe den Stand auf dem iPhone."]
                XCTAssertTrue(remedy.exists)
                if !remedy.isHittable { app.swipeUp() }
                XCTAssertTrue(remedy.isHittable)
            }
            assertDisplayOnly(app)
            app.terminate()
        }
    }
    func testValidDuplicateAndOldLiveSignalsOnlyOutputOnce() {
        let app = launch("signals")
        XCTAssertTrue(app.staticTexts["watch-test-output-count"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["watch-test-output-count"].label, "Signale: 1")
        assertDisplayOnly(app)
    }
    private func launch(_ fixture: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--watch-status-ui-test", fixture]
        app.launch()
        return app
    }
    private func assertDisplayOnly(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        for id in ["timer-toggle", "timer-stop", "timer-remaining", "test-clock-advance", "select-Testtraining"] {
            XCTAssertFalse(app.descendants(matching: .any)[id].exists, file: file, line: line)
        }
        XCTAssertEqual(app.buttons.count, 0, file: file, line: line)
    }
}
