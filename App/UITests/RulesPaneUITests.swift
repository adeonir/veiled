import AppKit
import XCTest

/// The rules pane observed through the dashboard window: the search and ignored
/// path editors.
///
/// The dashboard window carries the pane; the popover is not reachable from the
/// test runner while the console session is locked.
@MainActor
final class RulesPaneUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // The search and ignored paths are editable on the rules pane: rows can be added
    // and removed, and the pane shows what the saved configuration reloads.
    func testSearchAndIgnoredPathsAreEditableOnThePane() throws {
        let app = Self.launchApp(["VEILED_CONFIG_DIR": Self.makeTemporaryConfigDirectory()])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["sidebar.item.rules"].click()

        let home = String(cString: getpwuid(getuid())!.pointee.pw_dir)
        XCTAssertTrue(dashboard.staticTexts.matchingText(home).waitForExistence(timeout: 5), "the default search path is listed")
        XCTAssertTrue(dashboard.staticTexts.matchingText(home + "/.Trash").exists, "the default ignored paths are listed")

        let searchField = app.textFields["rules.searchPathField"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        Self.type("/private/tmp/veiled-ui-test-search", into: searchField)
        Self.clickEnabled(app.buttons["rules.addSearchPath"])
        let added = dashboard.buttons["rules.removeSearchPath./private/tmp/veiled-ui-test-search"]
        XCTAssertTrue(added.waitForExistence(timeout: 5), "the added search path shows on the pane")

        let removed = NSPredicate(format: "exists == 0")
        added.click()
        expectation(for: removed, evaluatedWith: added)
        waitForExpectations(timeout: 5, handler: nil)

        let ignoreField = app.textFields["rules.ignorePathField"]
        XCTAssertTrue(ignoreField.waitForExistence(timeout: 5))
        Self.type("/private/tmp/veiled-ui-test-ignore", into: ignoreField)
        Self.clickEnabled(app.buttons["rules.addIgnorePath"])
        let ignored = dashboard.buttons["rules.removeIgnorePath./private/tmp/veiled-ui-test-ignore"]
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
