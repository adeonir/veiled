import XCTest

/// The automation pane observed through the dashboard window: the daily scan
/// toggle, the launch-at-login option, and the path editors.
///
/// The dashboard window carries the pane; the popover is not reachable from the
/// test runner while the console session is locked.
@MainActor
final class AutomationPaneUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // Toggling the daily scan on shows the next run at the daily time, and
    // toggling it off removes it again.
    func testDailyScanToggleActivatesAndDeactivatesTheAgent() throws {
        let app = Self.launchApp(["VEILED_AUTOMATION": "off"])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))

        let toggle = app.switches["automation.dailyScan"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "the automation pane should carry the daily scan toggle")
        XCTAssertEqual(toggle.value as? String, "0", "a fresh installation starts with the daily scan off")

        toggle.click()
        let nextRun = dashboard.descendants(matching: .any)["status.nextScan"]
        XCTAssertTrue(nextRun.waitForExistence(timeout: 5), "activating the daily scan schedules the next run")
        let timeAtThree = dashboard.staticTexts.containing(NSPredicate(format: "label CONTAINS '3:00 AM'")).firstMatch
        XCTAssertTrue(timeAtThree.exists, "the scheduled run keeps the 3:00 daily time")
        XCTAssertEqual(toggle.value as? String, "1")

        toggle.click()
        let gone = NSPredicate(format: "exists == 0")
        expectation(for: gone, evaluatedWith: nextRun)
        waitForExpectations(timeout: 5, handler: nil)
        XCTAssertEqual(toggle.value as? String, "0", "deactivating the daily scan stops the schedule")
    }

    // The launch-at-login option starts off and follows the toggle.
    func testLaunchAtLoginIsOffByDefaultAndToggles() throws {
        let app = Self.launchApp()
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))

        let toggle = app.switches["automation.loginItem"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "the automation pane should carry the launch-at-login toggle")
        XCTAssertEqual(toggle.value as? String, "0", "launch at login is off by default")

        toggle.click()
        let on = NSPredicate(format: "value == '1'")
        expectation(for: on, evaluatedWith: toggle)
        waitForExpectations(timeout: 5, handler: nil)

        toggle.click()
        let off = NSPredicate(format: "value == '0'")
        expectation(for: off, evaluatedWith: toggle)
        waitForExpectations(timeout: 5, handler: nil)
    }

    // The search and ignored paths are editable on the pane: rows can be added
    // and removed, and the pane shows what the saved configuration reloads.
    func testSearchAndIgnoredPathsAreEditableOnThePane() throws {
        let app = Self.launchApp(["VEILED_CONFIG_DIR": Self.makeTemporaryConfigDirectory()])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))

        XCTAssertTrue(dashboard.staticTexts[NSHomeDirectory()].waitForExistence(timeout: 5), "the default search path is listed")
        XCTAssertTrue(dashboard.staticTexts[NSHomeDirectory() + "/.Trash"].exists, "the default ignored paths are listed")

        let searchField = app.textFields["automation.searchPathField"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.click()
        searchField.typeText("/private/tmp/veiled-ui-test-search")
        app.buttons["automation.addSearchPath"].click()
        let added = dashboard.staticTexts["/private/tmp/veiled-ui-test-search"]
        XCTAssertTrue(added.waitForExistence(timeout: 5), "the added search path shows on the pane")

        dashboard.buttons["automation.removeSearchPath./private/tmp/veiled-ui-test-search"].click()
        let removed = NSPredicate(format: "exists == 0")
        expectation(for: removed, evaluatedWith: added)
        waitForExpectations(timeout: 5, handler: nil)

        let ignoreField = app.textFields["automation.ignorePathField"]
        XCTAssertTrue(ignoreField.waitForExistence(timeout: 5))
        ignoreField.click()
        ignoreField.typeText("/private/tmp/veiled-ui-test-ignore")
        app.buttons["automation.addIgnorePath"].click()
        let ignored = dashboard.staticTexts["/private/tmp/veiled-ui-test-ignore"]
        XCTAssertTrue(ignored.waitForExistence(timeout: 5), "the added ignored path shows on the pane")

        dashboard.buttons["automation.removeIgnorePath./private/tmp/veiled-ui-test-ignore"].click()
        expectation(for: removed, evaluatedWith: ignored)
        waitForExpectations(timeout: 5, handler: nil)
    }

    // MARK: Helpers

    /// An empty data directory for the app, so the pane edits a sandboxed config.
    private static func makeTemporaryConfigDirectory() -> String {
        let path = NSTemporaryDirectory() + "veiled-ui-tests/\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        return path
    }

    /// Launches the app with the dashboard window open, since the menu bar item
    /// and the popover are not reachable from the test runner.
    private static func launchApp(_ environment: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["VEILED_UI_TEST"] = "1"
        for (key, value) in environment {
            app.launchEnvironment[key] = value
        }
        app.launch()
        return app
    }
}
