import XCTest

/// The app's interface observed through the dashboard window and the app menu.
///
/// The popover opens from the menu bar item, which the test runner cannot reach
/// while the console session is locked; those surfaces are validated manually.
@MainActor
final class VeiledUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // The app menu carries the item that opens the dashboard.
    func testAppMenuCarriesTheDashboardItem() throws {
        let app = Self.launchApp()
        defer { app.terminate() }

        let item = app.menuBarItems["Dashboard"].menus.menuItems["Open Dashboard"]
        XCTAssertTrue(item.waitForExistence(timeout: 5), "the Dashboard menu should carry Open Dashboard")
    }

    // The app menu opens the dashboard window.
    func testAppMenuOpensTheDashboard() throws {
        let app = Self.launchApp()
        defer { app.terminate() }
        app.activate()

        let dashboardMenu = app.menuBarItems["Dashboard"]
        XCTAssertTrue(dashboardMenu.waitForExistence(timeout: 5))
        var opened = false
        for _ in 0..<3 where !opened {
            dashboardMenu.click()
            let item = app.menuItems["Open Dashboard"]
            if item.waitForExistence(timeout: 2) {
                item.click()
                opened = app.dashboard().exists
            }
        }
        XCTAssertTrue(opened, "Open Dashboard should open the dashboard window")
    }

    // Before the first scan, the dashboard indicates that no scan has run and
    // offers the preview action.
    func testDashboardIndicatesNoScanHasRunAndOffersThePreview() throws {
        let app = Self.launchApp()
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        XCTAssertTrue(dashboard.descendants(matching: .any)["status.noScan"].exists)
        XCTAssertTrue(dashboard.buttons["status.previewScan"].exists)
    }

    // When automation is active, the dashboard shows the next run time; the
    // preview action opens the preview window.
    func testAutomationActiveShowsTheNextRunAndPreviewOpensTheFlow() throws {
        let app = Self.launchApp(["VEILED_AUTOMATION": "on"])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        XCTAssertTrue(dashboard.descendants(matching: .any)["status.nextScan"].exists)
        XCTAssertTrue(dashboard.buttons["status.previewScan"].isHittable)

        dashboard.buttons["status.previewScan"].click()
        XCTAssertTrue(app.descendants(matching: .any)["preview.frame"].waitForExistence(timeout: 5))
    }

    // When automation is inactive, no next run time is shown.
    func testAutomationInactiveShowsNoNextRun() throws {
        let app = Self.launchApp(["VEILED_AUTOMATION": "off"])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        XCTAssertFalse(dashboard.descendants(matching: .any)["status.nextScan"].exists)
    }

    // Creating a rule validates the name inline: required, no slash, not a
    // builtin name; an invalid rule cannot be saved, a valid one without
    // siblings is saved and listed.
    func testRulesPaneValidatesTheNameInlineWhileCreating() throws {
        let app = Self.launchApp()
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))

        let new = dashboard.buttons["rules.new"]
        XCTAssertTrue(new.waitForExistence(timeout: 5), "the rules pane should offer creating a rule")
        new.click()

        let nameField = dashboard.textFields["rules.nameField"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        XCTAssertEqual(dashboard.staticTexts["rules.nameProblem"].label, "A name is required")
        XCTAssertFalse(dashboard.buttons["rules.save"].isEnabled)

        Self.setField(nameField, to: "node_modules")
        XCTAssertEqual(dashboard.staticTexts["rules.nameProblem"].label, "This name is already on the Veiled list")
        XCTAssertFalse(dashboard.buttons["rules.save"].isEnabled)

        Self.setField(nameField, to: "a/b")
        XCTAssertEqual(dashboard.staticTexts["rules.nameProblem"].label, "The name may not contain a slash")
        XCTAssertFalse(dashboard.buttons["rules.save"].isEnabled)

        Self.setField(nameField, to: "tmp")
        XCTAssertFalse(dashboard.staticTexts["rules.nameProblem"].exists)
        XCTAssertTrue(dashboard.buttons["rules.save"].isEnabled)

        dashboard.buttons["rules.save"].click()
        let row = dashboard.descendants(matching: .any)["rules.name.0"]
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the saved rule should be listed")
        XCTAssertEqual(row.label, "tmp")
        XCTAssertEqual(dashboard.descendants(matching: .any)["rules.siblings.0"].label, "the name decides")
    }

    // Editing a rule validates the name inline with the same reasons.
    func testRulesPaneValidatesTheNameInlineWhileEditing() throws {
        let root = Self.seedConfig([["name": "gen", "siblings": ["a.txt"]]])
        defer { try? FileManager.default.removeItem(atPath: root) }
        let app = Self.launchApp(["VEILED_CONFIG_DIR": root])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))

        let edit = dashboard.buttons["rules.edit.0"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5), "the listed rule should offer editing")
        edit.click()

        let nameField = dashboard.textFields["rules.nameField"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        XCTAssertEqual(nameField.value as? String, "gen")

        Self.setField(nameField, to: "node_modules")
        XCTAssertEqual(dashboard.staticTexts["rules.nameProblem"].label, "This name is already on the Veiled list")
        XCTAssertFalse(dashboard.buttons["rules.save"].isEnabled)

        Self.setField(nameField, to: "a/b")
        XCTAssertEqual(dashboard.staticTexts["rules.nameProblem"].label, "The name may not contain a slash")

        Self.setField(nameField, to: "tmp2")
        XCTAssertFalse(dashboard.staticTexts["rules.nameProblem"].exists)

        dashboard.buttons["rules.save"].click()
        let row = dashboard.descendants(matching: .any)["rules.name.0"]
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the edited rule should replace the old name")
        XCTAssertEqual(row.label, "tmp2")
        XCTAssertEqual(dashboard.descendants(matching: .any)["rules.siblings.0"].label, "a.txt")
    }

    // Without disk access, the dashboard shows the warning with the shortcut
    // to System Settings, instead of a silently incomplete scan.
    func testMissingDiskAccessShowsTheWarningWithTheSystemSettingsShortcut() throws {
        let app = Self.launchApp(["VEILED_DISK_ACCESS": "missing"])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        XCTAssertTrue(dashboard.descendants(matching: .any)["diskAccess.warning"].exists)
        XCTAssertTrue(dashboard.buttons["diskAccess.openSystemSettings"].exists)
    }

    // With disk access granted, no warning is shown.
    func testGrantedDiskAccessShowsNoWarning() throws {
        let app = Self.launchApp(["VEILED_DISK_ACCESS": "granted"])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        XCTAssertFalse(dashboard.descendants(matching: .any)["diskAccess.warning"].exists)
    }

    // MARK: Helpers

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

    /// Writes a core config with the given rules to a temporary data directory
    /// the app reads through `VEILED_CONFIG_DIR`.
    private static func seedConfig(_ rules: [[String: Any]]) -> String {
        let root = NSTemporaryDirectory() + "veiled-uitests-\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: root + "/core", withIntermediateDirectories: true)
        let object: [String: Any] = ["config_version": 2, "rules": rules]
        if let data = try? JSONSerialization.data(withJSONObject: object) {
            try? data.write(to: URL(fileURLWithPath: root + "/core/config.json"))
        }
        return root
    }

    /// Replaces a text field's content.
    private static func setField(_ field: XCUIElement, to value: String) {
        field.click()
        field.typeKey("a", modifierFlags: .command)
        field.typeText(value)
    }
}

extension XCUIApplication {
    /// The dashboard window's root element.
    func dashboard() -> XCUIElement {
        descendants(matching: .any)["dashboard.frame"]
    }
}
