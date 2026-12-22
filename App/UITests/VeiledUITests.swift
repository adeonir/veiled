import AppKit
import Darwin
import XCTest

@MainActor
final class VeiledUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testAppMenuCarriesTheDashboardItem() throws {
        let app = Self.launchApp()
        defer { app.terminate() }

        let item = app.menuBarItems["Veiled"].menus.menuItems["Open Dashboard"]
        XCTAssertTrue(item.waitForExistence(timeout: 5), "the Veiled menu should carry Open Dashboard")
    }

    func testAppMenuOpensTheDashboard() throws {
        let app = Self.launchApp()
        defer { app.terminate() }
        app.activate()

        let dashboardMenu = app.menuBarItems["Veiled"]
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

    func testDashboardShowsTheSidebarAndOnePaneUnderItsTitle() throws {
        let app = Self.launchApp(["VEILED_AUTOMATION": "off"])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        XCTAssertEqual(app.windows["Dashboard"].frame.width, 920, accuracy: 1, "the window is 920 wide")
        XCTAssertEqual(dashboard.frame.height, 570, accuracy: 1, "the window content is 570 high")

        let sidebar = dashboard.descendants(matching: .any)["sidebar.frame"]
        XCTAssertTrue(sidebar.exists, "the sidebar")
        XCTAssertEqual(sidebar.frame.width, 186, accuracy: 1, "the sidebar is 186 wide")
        XCTAssertEqual(sidebar.frame.height, 570, accuracy: 1, "the sidebar runs the window's full height")
        XCTAssertTrue(sidebar.staticTexts["Veiled"].exists, "the brand sits in the sidebar")
        for pane in ["overview", "exclusions", "scanLocations", "rules", "automation", "updates"] {
            XCTAssertTrue(sidebar.buttons["sidebar.item.\(pane)"].exists, "the \(pane) row")
        }

        XCTAssertEqual(dashboard.staticTexts["dashboard.title"].value as? String, "Overview", "the pane title")
        XCTAssertTrue(dashboard.descendants(matching: .any)["overview.section"].exists, "the Overview content")
        XCTAssertFalse(dashboard.buttons["rules.new"].exists, "one pane at a time")
        XCTAssertFalse(dashboard.descendants(matching: .any)["automation.pane"].exists)
        XCTAssertFalse(dashboard.buttons["updates.check"].exists)
    }

    func testSidebarRowsShowTheirPane() throws {
        let app = Self.launchApp(["VEILED_AUTOMATION": "off"])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))

        dashboard.buttons["sidebar.item.exclusions"].click()
        XCTAssertEqual(dashboard.staticTexts["dashboard.title"].value as? String, "Exclusions")
        XCTAssertTrue(dashboard.textFields["exclusions.search"].waitForExistence(timeout: 5))
        XCTAssertFalse(dashboard.descendants(matching: .any)["overview.section"].exists)

        dashboard.buttons["sidebar.item.rules"].click()
        XCTAssertEqual(dashboard.staticTexts["dashboard.title"].value as? String, "Rules")
        XCTAssertTrue(dashboard.buttons["rules.new"].waitForExistence(timeout: 5))
        XCTAssertFalse(dashboard.textFields["exclusions.search"].exists)

        dashboard.buttons["sidebar.item.automation"].click()
        XCTAssertEqual(dashboard.staticTexts["dashboard.title"].value as? String, "Automation")
        XCTAssertTrue(app.descendants(matching: .any)["automation.dailyScan"].waitForExistence(timeout: 5))
        XCTAssertFalse(dashboard.buttons["rules.new"].exists)

        dashboard.buttons["sidebar.item.updates"].click()
        XCTAssertEqual(dashboard.staticTexts["dashboard.title"].value as? String, "Updates")
        XCTAssertTrue(dashboard.descendants(matching: .any)["updates.version"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["automation.dailyScan"].exists)

        dashboard.buttons["sidebar.item.overview"].click()
        XCTAssertEqual(dashboard.staticTexts["dashboard.title"].value as? String, "Overview")
        XCTAssertTrue(dashboard.descendants(matching: .any)["overview.section"].waitForExistence(timeout: 5))
        XCTAssertFalse(dashboard.descendants(matching: .any)["updates.version"].exists)
    }

    func testOverviewIndicatesNoScanHasRunAndCarriesThePreviewInItsHeader() throws {
        let app = Self.launchApp(["VEILED_AUTOMATION": "off"])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        XCTAssertTrue(dashboard.descendants(matching: .any)["status.noScan"].exists)
        XCTAssertTrue(dashboard.buttons["overview.previewScan"].exists)
        XCTAssertEqual(dashboard.buttons.matching(identifier: "overview.previewScan").count, 1, "one preview action")
        XCTAssertFalse(dashboard.buttons["status.previewScan"].exists, "the scan status section offers no preview")
    }

    func testAutomationActiveShowsTheNextRunAndPreviewOpensTheFlow() throws {
        let app = Self.launchApp(["VEILED_AUTOMATION": "on"])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        XCTAssertTrue(dashboard.descendants(matching: .any)["status.nextScan"].exists)
        XCTAssertTrue(dashboard.buttons["overview.previewScan"].isHittable)

        dashboard.buttons["overview.previewScan"].click()
        XCTAssertTrue(app.descendants(matching: .any)["preview.frame"].waitForExistence(timeout: 5))
    }

    func testAutomationInactiveShowsTheNextScanOff() throws {
        let app = Self.launchApp(["VEILED_AUTOMATION": "off"])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        XCTAssertEqual(dashboard.staticTexts["status.nextScan"].text, "Next scan Off")
    }

    func testRulesPaneValidatesTheNameInlineWhileCreating() throws {
        let base = try Self.makeDataDirectory()
        defer { try? FileManager.default.removeItem(at: base) }
        try Self.seedConfig(base, json: "{}")

        let app = Self.launchApp(["VEILED_CONFIG_DIR": base.path])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["sidebar.item.rules"].click()

        let new = dashboard.buttons["rules.new"]
        XCTAssertTrue(new.waitForExistence(timeout: 5), "the rules pane should offer creating a rule")
        new.click()

        let nameField = app.textFields["rules.nameField"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["rules.nameProblem"].exists, "an empty name shows the hint, not an error")
        XCTAssertFalse(app.buttons["rules.save"].isEnabled)

        Self.setField(nameField, to: "node_modules")
        XCTAssertEqual(app.staticTexts["rules.nameProblem"].text, "This name is already on the list")
        XCTAssertFalse(app.buttons["rules.save"].isEnabled)

        Self.setField(nameField, to: "a/b")
        XCTAssertEqual(app.staticTexts["rules.nameProblem"].text, "The name may not contain a slash")
        XCTAssertFalse(app.buttons["rules.save"].isEnabled)

        Self.setField(nameField, to: "tmp")
        XCTAssertFalse(app.staticTexts["rules.nameProblem"].exists)
        XCTAssertTrue(app.buttons["rules.save"].isEnabled)

        app.buttons["rules.save"].click()
        let row = dashboard.descendants(matching: .any)["rules.name.0"]
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the saved rule should be listed")
        XCTAssertEqual(row.text, "tmp")
        XCTAssertEqual(dashboard.descendants(matching: .any)["rules.siblings.0"].text, "None")
    }

    func testRulesPaneValidatesTheNameInlineWhileEditing() throws {
        let root = Self.seedConfig([["name": "gen", "siblings": ["a.txt"]]])
        defer { try? FileManager.default.removeItem(atPath: root) }
        let app = Self.launchApp(["VEILED_CONFIG_DIR": root])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["sidebar.item.rules"].click()

        let listed = dashboard.descendants(matching: .any)["rules.name.0"]
        XCTAssertTrue(listed.waitForExistence(timeout: 5), "the rule should be listed")
        listed.click()
        let edit = dashboard.buttons["rules.edit"]
        XCTAssertTrue(edit.isEnabled, "the selected rule should offer editing")
        edit.click()

        let nameField = app.textFields["rules.nameField"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        XCTAssertEqual(nameField.value as? String, "gen")

        Self.setField(nameField, to: "node_modules")
        XCTAssertEqual(app.staticTexts["rules.nameProblem"].text, "This name is already on the list")
        XCTAssertFalse(app.buttons["rules.save"].isEnabled)

        Self.setField(nameField, to: "a/b")
        XCTAssertEqual(app.staticTexts["rules.nameProblem"].text, "The name may not contain a slash")

        Self.setField(nameField, to: "tmp2")
        XCTAssertFalse(app.staticTexts["rules.nameProblem"].exists)

        app.buttons["rules.save"].click()
        let row = dashboard.descendants(matching: .any)["rules.name.0"]
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the edited rule should replace the old name")
        XCTAssertEqual(row.text, "tmp2")
        XCTAssertEqual(dashboard.descendants(matching: .any)["rules.siblings.0"].text, "a.txt")
    }

    func testMissingDiskAccessShowsTheWarningWithTheSystemSettingsShortcut() throws {
        let app = Self.launchApp(["VEILED_DISK_ACCESS": "missing"])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        XCTAssertTrue(dashboard.descendants(matching: .any)["diskAccess.warning"].exists)
        XCTAssertTrue(dashboard.buttons["diskAccess.openSystemSettings"].exists)
    }

    func testGrantedDiskAccessShowsNoWarning() throws {
        let app = Self.launchApp(["VEILED_DISK_ACCESS": "granted"])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        XCTAssertFalse(dashboard.descendants(matching: .any)["diskAccess.warning"].exists)
    }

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
        dashboard.buttons["sidebar.item.exclusions"].click()
        XCTAssertTrue(dashboard.descendants(matching: .any).identified(alpha).waitForExistence(timeout: 5), "the seeded exclusion should be listed")
        XCTAssertTrue(dashboard.descendants(matching: .any).identified(beta).exists)

        let search = dashboard.textFields["exclusions.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5), "the pane should offer a search field")
        search.click()
        search.typeText("beta")
        Self.awaitDisappearance(of: dashboard.descendants(matching: .any).identified(alpha))
        XCTAssertTrue(dashboard.descendants(matching: .any).identified(beta).exists)

        search.typeKey("a", modifierFlags: .command)
        search.typeText("veiled-ui-")
        XCTAssertTrue(dashboard.descendants(matching: .any).identified(alpha).waitForExistence(timeout: 5), "a path match should list the exclusion again")
        XCTAssertTrue(dashboard.descendants(matching: .any).identified(beta).exists)
    }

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
        dashboard.buttons["sidebar.item.exclusions"].click()
        let alphaRow = dashboard.descendants(matching: .any).identified(alpha)
        XCTAssertTrue(alphaRow.waitForExistence(timeout: 5))
        let removeButton = dashboard.buttons["exclusions.minus"]
        XCTAssertFalse(removeButton.isEnabled, "without a selection there is nothing to remove")
        alphaRow.click()
        XCTAssertTrue(removeButton.isEnabled, "selecting a row should enable the remove control")
        removeButton.click()

        Self.awaitDisappearance(of: alphaRow)
        XCTAssertTrue(dashboard.descendants(matching: .any).identified(beta).exists, "the other exclusion should stay")
        XCTAssertFalse(fixture.isExcluded(alpha), "the attribute should be cleared")
        XCTAssertTrue(fixture.isExcluded(beta), "the other attribute should stay")
        let registry = try XCTUnwrap(fixture.readRegistry())
        XCTAssertEqual(registry["paths"] as? [String], [beta])
    }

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
        dashboard.buttons["sidebar.item.exclusions"].click()
        let removeAll = dashboard.buttons["exclusions.removeAll"]
        XCTAssertTrue(removeAll.waitForExistence(timeout: 5))
        removeAll.click()

        let confirm = app.descendants(matching: .any)["exclusions.confirmRemoveAll"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Remove All should ask for confirmation")

        app.descendants(matching: .any)["exclusions.cancelRemoveAll"].click()
        XCTAssertTrue(dashboard.descendants(matching: .any).identified(alpha).waitForExistence(timeout: 5), "cancelling should keep the exclusions")
        XCTAssertTrue(dashboard.descendants(matching: .any).identified(beta).exists)
        XCTAssertTrue(fixture.isExcluded(alpha), "cancelling should keep the attribute")

        removeAll.click()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.click()

        Self.awaitDisappearance(of: dashboard.descendants(matching: .any).identified(alpha))
        Self.awaitDisappearance(of: dashboard.descendants(matching: .any).identified(beta))
        XCTAssertTrue(dashboard.descendants(matching: .any)["exclusions.empty"].waitForExistence(timeout: 5))
        XCTAssertFalse(fixture.isExcluded(alpha))
        XCTAssertFalse(fixture.isExcluded(beta))
        let registry = try XCTUnwrap(fixture.readRegistry())
        XCTAssertEqual(registry["paths"] as? [String], [])
    }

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
        dashboard.buttons["sidebar.item.exclusions"].click()
        XCTAssertTrue(dashboard.staticTexts["2 folders excluded"].waitForExistence(timeout: 5), "the footer should count the folders")
        XCTAssertTrue(dashboard.descendants(matching: .any)["exclusions.unmeasured"].exists, "without a measurement the pane says so")

        let recalculate = dashboard.buttons["exclusions.recalculate"]
        XCTAssertTrue(recalculate.exists, "the pane should offer Recalculate")
        XCTAssertTrue(recalculate.isEnabled)
        recalculate.click()

        XCTAssertTrue(
            dashboard.descendants(matching: .any)["exclusions.measured"].waitForExistence(timeout: 10),
            "Recalculate should show the last measurement time"
        )
        XCTAssertEqual(dashboard.staticTexts.matching(identifier: "exclusions.size").count, 2, "each folder should show its saved space")
        let registry = try XCTUnwrap(fixture.readRegistry())
        XCTAssertEqual(registry["saved_bytes"] as? Int, 16)
        XCTAssertNotNil(registry["saved_bytes_measured_at"])
    }

    func testAddFolderThroughTheSelectionDialogRegistersIt() throws {
        let fixture = try ExclusionFixture()
        defer { fixture.cleanUp() }
        let fresh = try fixture.folder("fresh-project")
        try fixture.seedRegistry(paths: [])
        let app = Self.launchApp(["VEILED_CONFIG_DIR": fixture.configPath])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["sidebar.item.exclusions"].click()
        XCTAssertTrue(dashboard.descendants(matching: .any)["exclusions.empty"].exists)

        dashboard.buttons["exclusions.add"].click()
        XCTAssertTrue(Self.chooseInOpenPanel(app, path: fresh), "the dialog should let the test pick a folder")

        let row = dashboard.descendants(matching: .any).identified(fresh)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "the chosen folder should appear in the list")
        XCTAssertTrue(fixture.isExcluded(fresh), "the folder should carry the exclusion attribute")
        let registry = try XCTUnwrap(fixture.readRegistry())
        XCTAssertEqual(registry["paths"] as? [String], [fresh])
    }

    func testOverviewShowsSavedSpaceByFolderAndStatus() throws {
        let base = try Self.makeDataDirectory()
        defer { try? FileManager.default.removeItem(at: base) }
        let folder = try Self.makeFolder(named: "node_modules", bytes: 2048, inside: base)
        try Self.seedRegistry(base, paths: [folder], savedBytes: 2048)
        try Self.seedConfig(base, json: "{}")

        let app = Self.launchApp(["VEILED_CONFIG_DIR": base.path, "VEILED_AUTOMATION": "off"])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        let legend = dashboard.descendants(matching: .any)["overview.legend"]
        XCTAssertTrue(legend.staticTexts["node_modules"].waitForExistence(timeout: 5), "the folder in the legend")
        XCTAssertTrue(legend.staticTexts["2 KB"].exists, "the saved space per folder")
        XCTAssertTrue(dashboard.staticTexts["Space by folder"].exists)
        XCTAssertEqual(dashboard.staticTexts["overview.outOfBackup.caption"].text, "1 folder out of backup")
        XCTAssertTrue(dashboard.descendants(matching: .any)["overview.daemon"].exists, "the daily scan card")
        XCTAssertTrue(dashboard.staticTexts["Inactive"].exists, "the daily scan pill")
        XCTAssertEqual(dashboard.staticTexts["status.nextScan"].text, "Next scan Off")
        XCTAssertTrue(dashboard.descendants(matching: .any)["overview.config"].exists, "the configuration card")
        XCTAssertTrue(dashboard.staticTexts["Valid"].exists, "the config validity")
        XCTAssertTrue(dashboard.descendants(matching: .any)["overview.progressBar"].exists, "the segmented progress bar")
        XCTAssertFalse(dashboard.staticTexts["Managed exclusions"].exists, "the old list is gone")
        XCTAssertFalse(dashboard.staticTexts["No exclusions are managed yet."].exists)
    }

    func testInvalidConfigurationShowsInTheConfigurationCardAndBlocksThePreview() throws {
        let base = try Self.makeDataDirectory()
        defer { try? FileManager.default.removeItem(at: base) }
        try Self.seedRegistry(base, paths: [], savedBytes: 0)
        try Self.seedConfig(base, json: #"{"search_paths": 42}"#)

        let app = Self.launchApp(["VEILED_CONFIG_DIR": base.path, "VEILED_AUTOMATION": "off"])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        XCTAssertTrue(dashboard.staticTexts["Invalid"].waitForExistence(timeout: 5), "the invalid pill")
        let error = dashboard.staticTexts["overview.config.error"]
        XCTAssertTrue(error.exists, "the configuration error")
        XCTAssertTrue(error.text.contains("search_paths"))
        XCTAssertTrue(dashboard.buttons["overview.config.showInFinder"].exists, "the Show in Finder action")
        XCTAssertFalse(dashboard.buttons["overview.previewScan"].isEnabled, "an invalid configuration blocks the scan")
        XCTAssertFalse(dashboard.descendants(matching: .any)["config.invalid"].exists, "no separate warning card")

        try Self.seedConfig(base, json: "{}")
        let preview = dashboard.buttons["overview.previewScan"]
        let unblocked = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: preview)
        XCTAssertEqual(
            XCTWaiter().wait(for: [unblocked], timeout: 5), .completed,
            "a valid configuration removes the block on the next reload"
        )
        XCTAssertFalse(dashboard.staticTexts["overview.config.error"].exists)
    }

    func testOpeningTheDashboardReloadsTheData() throws {
        let base = try Self.makeDataDirectory()
        defer { try? FileManager.default.removeItem(at: base) }
        let first = try Self.makeFolder(named: "node_modules", bytes: 2048, inside: base)
        let second = try Self.makeFolder(named: "target", bytes: 0, inside: base)
        try Self.seedRegistry(base, paths: [first], savedBytes: 2048)
        try Self.seedConfig(base, json: "{}")

        let app = Self.launchApp(["VEILED_CONFIG_DIR": base.path])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        XCTAssertTrue(dashboard.staticTexts["node_modules"].waitForExistence(timeout: 5))

        app.typeKey("w", modifierFlags: .command)
        let closed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: dashboard)
        XCTAssertEqual(XCTWaiter.wait(for: [closed], timeout: 5), .completed, "the dashboard closes")
        try Self.seedRegistry(base, paths: [first, second], savedBytes: 2048)

        app.activate()
        let dashboardMenu = app.menuBarItems["Veiled"]
        XCTAssertTrue(dashboardMenu.waitForExistence(timeout: 5))
        dashboardMenu.click()
        let item = app.menuItems["Open Dashboard"]
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.click()

        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        XCTAssertTrue(dashboard.staticTexts["target"].waitForExistence(timeout: 5), "the reopened dashboard shows the change")
    }

    func testDetectedChangesReloadTheDataWithoutRecalculatingSizes() throws {
        let base = try Self.makeDataDirectory()
        defer { try? FileManager.default.removeItem(at: base) }
        let folder = try Self.makeFolder(named: "node_modules", bytes: 2048, inside: base)
        let added = try Self.makeFolder(named: "target", bytes: 0, inside: base)
        try Self.seedRegistry(base, paths: [folder], savedBytes: 2048)
        try Self.seedConfig(base, json: "{}")

        let app = Self.launchApp(["VEILED_CONFIG_DIR": base.path])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        XCTAssertTrue(dashboard.staticTexts["2 KB"].waitForExistence(timeout: 5), "the measured size")

        let artifact = URL(fileURLWithPath: folder).appendingPathComponent("artifact.bin")
        let handle = try FileHandle(forWritingTo: artifact)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(count: 2048))
        try handle.close()
        try Self.seedRegistry(base, paths: [folder, added], savedBytes: 2048)

        XCTAssertTrue(dashboard.staticTexts["target"].waitForExistence(timeout: 5), "the change reloads the data")
        XCTAssertTrue(dashboard.staticTexts["2 KB"].exists, "the measured size is kept")
        XCTAssertFalse(dashboard.staticTexts["4 KB"].exists, "the size is not recalculated")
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

    private static func awaitDisappearance(of element: XCUIElement, timeout: TimeInterval = 5) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: timeout), .completed)
    }

    /// The path is pasted because typed keystrokes can drop the last character, and
    /// selecting the folder can confirm the panel before its button is reachable.
    private static func chooseInOpenPanel(_ app: XCUIApplication, path: String) -> Bool {
        let sheet = app.sheets.firstMatch
        guard sheet.waitForExistence(timeout: 10) else { return false }
        app.typeKey("g", modifierFlags: .command)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(path, forType: .string)
        app.typeKey("v", modifierFlags: .command)
        app.typeKey(XCUIKeyboardKey.return, modifierFlags: [])

        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: sheet)
        if XCTWaiter().wait(for: [dismissed], timeout: 3) == .completed { return true }

        let open = sheet.buttons["Open"].exists ? sheet.buttons["Open"] : sheet.buttons["Choose"]
        guard open.waitForExistence(timeout: 5), open.isEnabled else { return false }
        open.click()
        return true
    }

    private static func makeDataDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory.appendingPathComponent("core"), withIntermediateDirectories: true)
        return directory
    }

    private static func makeFolder(named name: String, bytes: Int, inside base: URL) throws -> String {
        let folder = base.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(count: bytes).write(to: folder.appendingPathComponent("artifact.bin"))
        return folder.path
    }

    private static func seedRegistry(_ directory: URL, paths: [String], savedBytes: UInt64) throws {
        let object: [String: Any] = ["paths": paths, "saved_bytes": savedBytes]
        let data = try JSONSerialization.data(withJSONObject: object)
        try data.write(to: directory.appendingPathComponent("core/registry.json"), options: .atomic)
    }

    private static func seedConfig(_ directory: URL, json: String) throws {
        try json.write(to: directory.appendingPathComponent("core/config.json"), atomically: true, encoding: .utf8)
    }

    private static func seedConfig(_ rules: [[String: Any]]) -> String {
        let root = NSTemporaryDirectory() + "veiled-uitests-\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: root + "/core", withIntermediateDirectories: true)
        let object: [String: Any] = ["config_version": 2, "rules": rules]
        if let data = try? JSONSerialization.data(withJSONObject: object) {
            try? data.write(to: URL(fileURLWithPath: root + "/core/config.json"))
        }
        return root
    }

    private static func setField(_ field: XCUIElement, to value: String) {
        field.click()
        field.typeKey("a", modifierFlags: .command)
        field.typeText(value)
    }
}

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

    func readRegistry() throws -> [String: Any]? {
        let url = URL(fileURLWithPath: configPath).appendingPathComponent("core/registry.json")
        let data = try Data(contentsOf: url)
        return try JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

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
    func dashboard() -> XCUIElement {
        descendants(matching: .any)["dashboard.frame"]
    }
}

extension XCUIElementQuery {
    /// The first element that displays the given text, which macOS exposes as the
    /// element's value rather than its label.
    func matchingText(_ text: String) -> XCUIElement {
        matching(NSPredicate(format: "label == %@ OR value == %@", text, text)).firstMatch
    }

    /// Long identifiers (a folder path) cannot go through the string subscript, which
    /// rejects them.
    func identified(_ identifier: String) -> XCUIElement {
        matching(NSPredicate(format: "identifier == %@", identifier)).firstMatch
    }
}

extension XCUIElement {
    /// The text the element displays, which macOS reports as its value for SwiftUI
    /// text.
    var text: String {
        label.isEmpty ? (value as? String) ?? "" : label
    }
}
