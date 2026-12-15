import AppKit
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
        dashboard.buttons["sidebar.item.automation"].click()

        let toggle = app.descendants(matching: .any)["automation.dailyScan"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "the automation pane should carry the daily scan toggle")
        XCTAssertFalse(Self.isOn(toggle), "a fresh installation starts with the daily scan off")

        toggle.click()
        dashboard.buttons["sidebar.item.overview"].click()
        let nextRun = dashboard.descendants(matching: .any)["status.nextScan"]
        XCTAssertTrue(nextRun.waitForExistence(timeout: 5), "activating the daily scan schedules the next run")
        let timeAtThree = dashboard.staticTexts
            .containing(NSPredicate(format: "label CONTAINS '3:00 AM' OR value CONTAINS '3:00 AM'")).firstMatch
        XCTAssertTrue(timeAtThree.waitForExistence(timeout: 5), "the scheduled run keeps the 3:00 daily time")

        dashboard.buttons["sidebar.item.automation"].click()
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertTrue(Self.isOn(toggle))

        toggle.click()
        dashboard.buttons["sidebar.item.overview"].click()
        let off = NSPredicate(format: "label == 'Next scan Off' OR value == 'Next scan Off'")
        expectation(for: off, evaluatedWith: nextRun)
        waitForExpectations(timeout: 5, handler: nil)

        dashboard.buttons["sidebar.item.automation"].click()
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertFalse(Self.isOn(toggle), "deactivating the daily scan stops the schedule")
    }

    // The launch-at-login option starts off and follows the toggle.
    func testLaunchAtLoginIsOffByDefaultAndToggles() throws {
        let app = Self.launchApp()
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["sidebar.item.automation"].click()

        let toggle = app.descendants(matching: .any)["automation.loginItem"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "the automation pane should carry the launch-at-login toggle")
        XCTAssertFalse(Self.isOn(toggle), "launch at login is off by default")

        toggle.click()
        let on = NSPredicate(format: "value == 1")
        expectation(for: on, evaluatedWith: toggle)
        waitForExpectations(timeout: 5, handler: nil)

        toggle.click()
        let off = NSPredicate(format: "value == 0")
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
        dashboard.buttons["sidebar.item.automation"].click()

        let home = String(cString: getpwuid(getuid())!.pointee.pw_dir)
        XCTAssertTrue(dashboard.staticTexts.matchingText(home).waitForExistence(timeout: 5), "the default search path is listed")
        XCTAssertTrue(dashboard.staticTexts.matchingText(home + "/.Trash").exists, "the default ignored paths are listed")

        let searchField = app.textFields["automation.searchPathField"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        Self.type("/private/tmp/veiled-ui-test-search", into: searchField)
        Self.clickEnabled(app.buttons["automation.addSearchPath"])
        let added = dashboard.buttons["automation.removeSearchPath./private/tmp/veiled-ui-test-search"]
        XCTAssertTrue(added.waitForExistence(timeout: 5), "the added search path shows on the pane")

        let removed = NSPredicate(format: "exists == 0")
        added.click()
        expectation(for: removed, evaluatedWith: added)
        waitForExpectations(timeout: 5, handler: nil)

        let ignoreField = app.textFields["automation.ignorePathField"]
        XCTAssertTrue(ignoreField.waitForExistence(timeout: 5))
        Self.type("/private/tmp/veiled-ui-test-ignore", into: ignoreField)
        Self.clickEnabled(app.buttons["automation.addIgnorePath"])
        let ignored = dashboard.buttons["automation.removeIgnorePath./private/tmp/veiled-ui-test-ignore"]
        XCTAssertTrue(ignored.waitForExistence(timeout: 5), "the added ignored path shows on the pane")

        ignored.click()
        expectation(for: removed, evaluatedWith: ignored)
        waitForExpectations(timeout: 5, handler: nil)
    }

    // MARK: Helpers

    /// Pastes into the field so the value is exact: typed keystrokes can drop the
    /// last character when SwiftUI updates the binding as they arrive.
    private static func type(_ text: String, into field: XCUIElement) {
        field.click()
        field.typeKey("a", modifierFlags: .command)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        field.typeKey("v", modifierFlags: .command)
        let matches = NSPredicate(format: "value == %@", text)
        let expectation = XCTNSPredicateExpectation(predicate: matches, object: field)
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: 5), .completed, "the field took \(text)")
    }

    /// Waits until the button enables for the typed path, then clicks it.
    private static func clickEnabled(_ button: XCUIElement, timeout: TimeInterval = 5) {
        XCTAssertTrue(button.waitForExistence(timeout: timeout))
        let enabled = NSPredicate(format: "enabled == true")
        let expectation = XCTNSPredicateExpectation(predicate: enabled, object: button)
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: timeout), .completed, "the add action enables once a path is typed")
        button.click()
    }

    /// The toggle's state, which macOS reports as a checkbox value rather than a
    /// switch's string.
    private static func isOn(_ toggle: XCUIElement) -> Bool {
        if let number = toggle.value as? NSNumber { return number.boolValue }
        return (toggle.value as? String) == "1"
    }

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
