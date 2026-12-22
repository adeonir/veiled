import AppKit
import XCTest

@MainActor
final class AutomationPaneUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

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

    /// The toggle's state, which macOS reports as a checkbox value rather than a
    /// switch's string.
    private static func isOn(_ toggle: XCUIElement) -> Bool {
        if let number = toggle.value as? NSNumber { return number.boolValue }
        return (toggle.value as? String) == "1"
    }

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
