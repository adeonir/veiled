import XCTest

/// The scan locations pane observed through the dashboard window: the search and
/// ignored path tables.
///
/// The dashboard window carries the pane; the popover is not reachable from the
/// test runner while the console session is locked.
@MainActor
final class ScanLocationsPaneUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // The search and ignored paths are editable on the scan locations pane: `+`
    // adds the folder picked in the dialog, `−` removes the selected row, and the
    // pane shows what the saved configuration reloads.
    func testSearchAndIgnoredPathsAreEditableOnThePane() throws {
        let configDirectory = Self.makeTemporaryDirectory()
        let panelDirectory = Self.makeTemporaryDirectory()
        let picked = panelDirectory + "/picked-folder"
        try FileManager.default.createDirectory(atPath: picked, withIntermediateDirectories: true)
        let resolved = URL(fileURLWithPath: picked).resolvingSymlinksInPath().path

        let app = Self.launchApp([
            "VEILED_CONFIG_DIR": configDirectory,
            "VEILED_OPEN_PANEL_DIR": panelDirectory,
        ])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["sidebar.item.scanLocations"].click()

        let home = String(cString: getpwuid(getuid())!.pointee.pw_dir)
        XCTAssertTrue(
            dashboard.descendants(matching: .any)["scanLocations.searchPaths.row.\(home)"].waitForExistence(timeout: 5),
            "the default search path is listed"
        )
        XCTAssertTrue(
            dashboard.descendants(matching: .any)["scanLocations.ignorePaths.row.\(home)/.Trash"].exists,
            "the default ignored paths are listed"
        )

        for table in ["scanLocations.searchPaths", "scanLocations.ignorePaths"] {
            dashboard.buttons["\(table).plus"].click()
            XCTAssertTrue(Self.chooseInOpenPanel(app, name: "picked-folder"), "the dialog should let the test pick the folder")
            let row = dashboard.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier IN %@", ["\(table).row.\(picked)", "\(table).row.\(resolved)"]))
                .firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5), "the picked folder shows in \(table)")

            row.click()
            Self.clickEnabled(dashboard.buttons["\(table).minus"])
            expectation(for: NSPredicate(format: "exists == 0"), evaluatedWith: row)
            waitForExpectations(timeout: 5, handler: nil)
        }
    }

    // MARK: Helpers

    /// Waits until the button enables for the selected row, then clicks it.
    private static func clickEnabled(_ button: XCUIElement, timeout: TimeInterval = 5) {
        XCTAssertTrue(button.waitForExistence(timeout: timeout))
        let enabled = NSPredicate(format: "enabled == true")
        let expectation = XCTNSPredicateExpectation(predicate: enabled, object: button)
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: timeout), .completed, "the action enables once a row is selected")
        button.click()
    }

    /// Picks a folder in the open panel: the folder's row in the list, then the
    /// panel's confirm button. Returns false when the panel is unreachable.
    private static func chooseInOpenPanel(_ app: XCUIApplication, name: String) -> Bool {
        let sheet = app.sheets.firstMatch
        guard sheet.waitForExistence(timeout: 10) else { return false }
        let row = sheet.textFields.matching(NSPredicate(format: "value == %@", name)).firstMatch
        guard row.waitForExistence(timeout: 5) else { return false }
        row.click()
        let open = sheet.buttons["Open"].exists
            ? sheet.buttons["Open"]
            : (sheet.buttons["Choose"].exists ? sheet.buttons["Choose"] : sheet.buttons["OKButton"])
        guard open.waitForExistence(timeout: 5) else { return false }
        open.click()
        return true
    }

    /// An empty temporary directory, so the pane edits a sandboxed config and the
    /// dialog opens on a known folder.
    private static func makeTemporaryDirectory() -> String {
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
