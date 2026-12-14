import Darwin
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

    // Searching filters the exclusions by name or path.
    func testSearchFiltersExclusionsByNameOrPath() throws {
        let fixture = try ExclusionFixture()
        defer { fixture.cleanUp() }
        let alpha = try fixture.folder("alpha-project")
        let beta = try fixture.folder("beta-project")
        try fixture.seedRegistry(paths: [alpha, beta])
        let app = Self.launchApp(["VEILED_CONFIG_DIR": fixture.configPath])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        XCTAssertTrue(dashboard.descendants(matching: .any)[alpha].waitForExistence(timeout: 5), "the seeded exclusion should be listed")
        XCTAssertTrue(dashboard.descendants(matching: .any)[beta].exists)

        let search = dashboard.textFields["exclusions.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5), "the pane should offer a search field")
        search.click()
        search.typeText("beta")
        Self.awaitDisappearance(of: dashboard.descendants(matching: .any)[alpha])
        XCTAssertTrue(dashboard.descendants(matching: .any)[beta].exists)

        search.typeKey("a", modifierFlags: .command)
        search.typeText("veiled-ui-")
        XCTAssertTrue(dashboard.descendants(matching: .any)[alpha].waitForExistence(timeout: 5), "a path match should list the exclusion again")
        XCTAssertTrue(dashboard.descendants(matching: .any)[beta].exists)
    }

    // MARK: Removing an individual exclusion

    // Removing an individual exclusion updates the list, the registry, and the attribute.
    func testRemovingAnExclusionUpdatesTheListRegistryAndAttribute() throws {
        let fixture = try ExclusionFixture()
        defer { fixture.cleanUp() }
        let alpha = try fixture.folder("alpha-project")
        let beta = try fixture.folder("beta-project")
        fixture.markExcluded(alpha)
        fixture.markExcluded(beta)
        try fixture.seedRegistry(paths: [alpha, beta], savedBytes: 2048, measuredAt: 1_765_000_000)
        let app = Self.launchApp(["VEILED_CONFIG_DIR": fixture.configPath])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        let alphaRow = dashboard.descendants(matching: .any)[alpha]
        XCTAssertTrue(alphaRow.waitForExistence(timeout: 5))
        let removeButton = alphaRow.buttons["exclusions.remove"]
        XCTAssertTrue(removeButton.exists, "each row should offer a remove action")
        removeButton.click()

        Self.awaitDisappearance(of: alphaRow)
        XCTAssertTrue(dashboard.descendants(matching: .any)[beta].exists, "the other exclusion should stay")
        XCTAssertFalse(fixture.isExcluded(alpha), "the attribute should be cleared")
        XCTAssertTrue(fixture.isExcluded(beta), "the other attribute should stay")
        let registry = try XCTUnwrap(fixture.readRegistry())
        XCTAssertEqual(registry["paths"] as? [String], [beta])
    }

    // MARK: Remove All

    // Remove All asks for confirmation before removing every exclusion.
    func testRemoveAllAsksForConfirmationAndRemovesEveryExclusion() throws {
        let fixture = try ExclusionFixture()
        defer { fixture.cleanUp() }
        let alpha = try fixture.folder("alpha-project")
        let beta = try fixture.folder("beta-project")
        fixture.markExcluded(alpha)
        fixture.markExcluded(beta)
        try fixture.seedRegistry(paths: [alpha, beta])
        let app = Self.launchApp(["VEILED_CONFIG_DIR": fixture.configPath])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        let removeAll = dashboard.buttons["exclusions.removeAll"]
        XCTAssertTrue(removeAll.waitForExistence(timeout: 5))
        removeAll.click()

        let confirm = app.descendants(matching: .any)["exclusions.confirmRemoveAll"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Remove All should ask for confirmation")

        app.descendants(matching: .any)["exclusions.cancelRemoveAll"].click()
        XCTAssertTrue(dashboard.descendants(matching: .any)[alpha].waitForExistence(timeout: 5), "cancelling should keep the exclusions")
        XCTAssertTrue(dashboard.descendants(matching: .any)[beta].exists)
        XCTAssertTrue(fixture.isExcluded(alpha), "cancelling should keep the attribute")

        removeAll.click()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.click()

        Self.awaitDisappearance(of: dashboard.descendants(matching: .any)[alpha])
        Self.awaitDisappearance(of: dashboard.descendants(matching: .any)[beta])
        XCTAssertTrue(dashboard.descendants(matching: .any)["exclusions.empty"].waitForExistence(timeout: 5))
        XCTAssertFalse(fixture.isExcluded(alpha))
        XCTAssertFalse(fixture.isExcluded(beta))
        let registry = try XCTUnwrap(fixture.readRegistry())
        XCTAssertEqual(registry["paths"] as? [String], [])
    }

    // MARK: Saved space measurement

    // The pane shows the last measurement and Recalculate recomputes the saved space.
    func testPaneShowsTheLastMeasurementAndRecalculateRecomputesIt() throws {
        let fixture = try ExclusionFixture()
        defer { fixture.cleanUp() }
        let alpha = try fixture.folder("alpha-project")
        let beta = try fixture.folder("beta-project")
        try fixture.seedRegistry(paths: [alpha, beta], savedBytes: 999, measuredAt: nil)
        let app = Self.launchApp(["VEILED_CONFIG_DIR": fixture.configPath])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        let saved = dashboard.descendants(matching: .any)["exclusions.saved"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5), "the pane should show the saved space")
        XCTAssertEqual(saved.label, "999 B")
        XCTAssertTrue(dashboard.descendants(matching: .any)["exclusions.unmeasured"].exists, "without a measurement the pane says so")

        let recalculate = dashboard.buttons["exclusions.recalculate"]
        XCTAssertTrue(recalculate.exists, "the pane should offer Recalculate")
        XCTAssertTrue(recalculate.isEnabled)
        recalculate.click()

        // Each folder holds one 8-byte file: 16 bytes together.
        let measured = NSPredicate(format: "label == %@", "16 B")
        let updated = XCTNSPredicateExpectation(predicate: measured, object: saved)
        XCTAssertEqual(XCTWaiter().wait(for: [updated], timeout: 10), .completed, "Recalculate should show the measured space")
        XCTAssertTrue(dashboard.descendants(matching: .any)["exclusions.measured"].exists, "the pane should show the last measurement time")
        let registry = try XCTUnwrap(fixture.readRegistry())
        XCTAssertEqual(registry["saved_bytes"] as? Int, 16)
        XCTAssertNotNil(registry["saved_bytes_measured_at"])
    }

    // MARK: Adding a folder

    // Adding a folder through the selection dialog applies the attribute and registers it.
    func testAddFolderThroughTheSelectionDialogRegistersIt() throws {
        let fixture = try ExclusionFixture()
        defer { fixture.cleanUp() }
        let fresh = try fixture.folder("fresh-project")
        try fixture.seedRegistry(paths: [])
        let app = Self.launchApp(["VEILED_CONFIG_DIR": fixture.configPath])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        XCTAssertTrue(dashboard.descendants(matching: .any)["exclusions.empty"].exists)

        dashboard.buttons["exclusions.add"].click()
        XCTAssertTrue(Self.chooseInOpenPanel(app, path: fresh), "the dialog should let the test pick a folder")

        let row = dashboard.descendants(matching: .any)[fresh]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "the chosen folder should appear in the list")
        XCTAssertTrue(fixture.isExcluded(fresh), "the folder should carry the exclusion attribute")
        let registry = try XCTUnwrap(fixture.readRegistry())
        XCTAssertEqual(registry["paths"] as? [String], [fresh])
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

    private static func awaitDisappearance(of element: XCUIElement, timeout: TimeInterval = 5) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: timeout), .completed)
    }

    /// Picks a folder in the open panel: the Go to Folder sheet, the path, and the
    /// panel's confirm button. Returns false when the panel is unreachable.
    private static func chooseInOpenPanel(_ app: XCUIApplication, path: String) -> Bool {
        let sheet = app.sheets.firstMatch
        guard sheet.waitForExistence(timeout: 10) else { return false }
        app.typeKey("g", modifierFlags: .command)
        let field = app.textFields.firstMatch
        guard field.waitForExistence(timeout: 5) else { return false }
        field.typeText("\(path)\r")
        let open = sheet.buttons["Open"].exists ? sheet.buttons["Open"] : sheet.buttons["Choose"]
        guard open.waitForExistence(timeout: 5) else { return false }
        open.click()
        return true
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

/// A redirected data directory with seeded exclusions, so the tests never touch
/// the person's own registry or backups.
private final class ExclusionFixture {
    let configPath: String
    private let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("veiled-ui-\(UUID().uuidString)", isDirectory: true)
        let config = root.appendingPathComponent("config", isDirectory: true)
        try FileManager.default.createDirectory(at: config.appendingPathComponent("core"), withIntermediateDirectories: true)
        configPath = config.path
    }

    func folder(_ name: String) throws -> String {
        let url = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try Data("contents".utf8).write(to: url.appendingPathComponent("file.txt"))
        return url.path
    }

    func seedRegistry(paths: [String], savedBytes: Int? = nil, measuredAt: Int? = nil) throws {
        var registry: [String: Any] = ["paths": paths]
        registry["saved_bytes"] = savedBytes
        registry["saved_bytes_measured_at"] = measuredAt
        let data = try JSONSerialization.data(withJSONObject: registry)
        try data.write(to: URL(fileURLWithPath: configPath).appendingPathComponent("core/registry.json"))
    }

    /// The registry file as the app left it.
    func readRegistry() throws -> [String: Any]? {
        let url = URL(fileURLWithPath: configPath).appendingPathComponent("core/registry.json")
        let data = try Data(contentsOf: url)
        return try JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    /// Marks the path with the exclusion attribute, the way a registered exclusion stands.
    func markExcluded(_ path: String) {
        let value = Array("com.apple.backupd".utf8)
        setxattr(path, "com.apple.metadata:com_apple_backup_excludeItem", value, value.count, 0, 0)
    }

    func isExcluded(_ path: String) -> Bool {
        getxattr(path, "com.apple.metadata:com_apple_backup_excludeItem", nil, 0, 0, 0) >= 0
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: root)
    }
}

extension XCUIApplication {
    /// The dashboard window's root element.
    func dashboard() -> XCUIElement {
        descendants(matching: .any)["dashboard.frame"]
    }
}
