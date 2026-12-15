import AppKit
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

        let item = app.menuBarItems["Veiled"].menus.menuItems["Open Dashboard"]
        XCTAssertTrue(item.waitForExistence(timeout: 5), "the Veiled menu should carry Open Dashboard")
    }

    // The app menu opens the dashboard window.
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

    // The dashboard is the settings window: a 186pt sidebar carrying the brand and
    // the five panes above one pane at a time under its title.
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
        for pane in ["overview", "exclusions", "rules", "automation", "updates"] {
            XCTAssertTrue(sidebar.buttons["sidebar.item.\(pane)"].exists, "the \(pane) row")
        }

        XCTAssertEqual(dashboard.staticTexts["dashboard.title"].value as? String, "Overview", "the pane title")
        XCTAssertTrue(dashboard.descendants(matching: .any)["overview.section"].exists, "the Overview content")
        XCTAssertFalse(dashboard.buttons["rules.new"].exists, "one pane at a time")
        XCTAssertFalse(dashboard.descendants(matching: .any)["automation.pane"].exists)
        XCTAssertFalse(dashboard.buttons["updates.check"].exists)
    }

    // Clicking each sidebar row shows that pane's content under its title.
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

    // Before the first scan, the Overview indicates that no scan has run and its
    // header carries the preview action; the scan status section carries none.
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

    // When automation is active, the Overview shows the next run time; the
    // preview action opens the scan sheet.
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

    // When automation is inactive, the next scan reads Off.
    func testAutomationInactiveShowsTheNextScanOff() throws {
        let app = Self.launchApp(["VEILED_AUTOMATION": "off"])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        XCTAssertEqual(dashboard.staticTexts["status.nextScan"].text, "Next scan Off")
    }

    // Creating a rule validates the name inline: required, no slash, not a
    // builtin name; an invalid rule cannot be saved, a valid one without
    // siblings is saved and listed.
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

        let nameField = dashboard.textFields["rules.nameField"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        XCTAssertEqual(dashboard.staticTexts["rules.nameProblem"].text, "A name is required")
        XCTAssertFalse(dashboard.buttons["rules.save"].isEnabled)

        Self.setField(nameField, to: "node_modules")
        XCTAssertEqual(dashboard.staticTexts["rules.nameProblem"].text, "This name is already on the Veiled list")
        XCTAssertFalse(dashboard.buttons["rules.save"].isEnabled)

        Self.setField(nameField, to: "a/b")
        XCTAssertEqual(dashboard.staticTexts["rules.nameProblem"].text, "The name may not contain a slash")
        XCTAssertFalse(dashboard.buttons["rules.save"].isEnabled)

        Self.setField(nameField, to: "tmp")
        XCTAssertFalse(dashboard.staticTexts["rules.nameProblem"].exists)
        XCTAssertTrue(dashboard.buttons["rules.save"].isEnabled)

        dashboard.buttons["rules.save"].click()
        let row = dashboard.descendants(matching: .any)["rules.name.0"]
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the saved rule should be listed")
        XCTAssertEqual(row.text, "tmp")
        XCTAssertEqual(dashboard.descendants(matching: .any)["rules.siblings.0"].text, "the name decides")
    }

    // Editing a rule validates the name inline with the same reasons.
    func testRulesPaneValidatesTheNameInlineWhileEditing() throws {
        let root = Self.seedConfig([["name": "gen", "siblings": ["a.txt"]]])
        defer { try? FileManager.default.removeItem(atPath: root) }
        let app = Self.launchApp(["VEILED_CONFIG_DIR": root])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["sidebar.item.rules"].click()

        let edit = dashboard.buttons["rules.edit.0"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5), "the listed rule should offer editing")
        edit.click()

        let nameField = dashboard.textFields["rules.nameField"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        XCTAssertEqual(nameField.value as? String, "gen")

        Self.setField(nameField, to: "node_modules")
        XCTAssertEqual(dashboard.staticTexts["rules.nameProblem"].text, "This name is already on the Veiled list")
        XCTAssertFalse(dashboard.buttons["rules.save"].isEnabled)

        Self.setField(nameField, to: "a/b")
        XCTAssertEqual(dashboard.staticTexts["rules.nameProblem"].text, "The name may not contain a slash")

        Self.setField(nameField, to: "tmp2")
        XCTAssertFalse(dashboard.staticTexts["rules.nameProblem"].exists)

        dashboard.buttons["rules.save"].click()
        let row = dashboard.descendants(matching: .any)["rules.name.0"]
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the edited rule should replace the old name")
        XCTAssertEqual(row.text, "tmp2")
        XCTAssertEqual(dashboard.descendants(matching: .any)["rules.siblings.0"].text, "Next to a.txt")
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
        dashboard.buttons["sidebar.item.exclusions"].click()
        XCTAssertTrue(dashboard.staticTexts["2 folders excluded"].waitForExistence(timeout: 5), "the footer should count the folders")
        XCTAssertTrue(dashboard.descendants(matching: .any)["exclusions.unmeasured"].exists, "without a measurement the pane says so")

        let recalculate = dashboard.buttons["exclusions.recalculate"]
        XCTAssertTrue(recalculate.exists, "the pane should offer Recalculate")
        XCTAssertTrue(recalculate.isEnabled)
        recalculate.click()

        // Each folder holds one 8-byte file: 16 bytes together.
        XCTAssertTrue(
            dashboard.descendants(matching: .any)["exclusions.measured"].waitForExistence(timeout: 10),
            "Recalculate should show the last measurement time"
        )
        XCTAssertEqual(dashboard.staticTexts.matching(identifier: "exclusions.size").count, 2, "each folder should show its saved space")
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

    // The Overview lists the managed exclusions with the saved space per folder, the
    // daemon state, the config validity, and the installed version.
    func testOverviewListsExclusionsWithSavedSpaceAndStatus() throws {
        let base = try Self.makeDataDirectory()
        defer { try? FileManager.default.removeItem(at: base) }
        let folder = try Self.makeFolder(named: "node_modules", bytes: 2048, inside: base)
        try Self.seedRegistry(base, paths: [folder], savedBytes: 2048)
        try Self.seedConfig(base, json: "{}")

        let app = Self.launchApp(["VEILED_CONFIG_DIR": base.path, "VEILED_AUTOMATION": "off"])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        XCTAssertTrue(dashboard.staticTexts["node_modules"].waitForExistence(timeout: 5), "the managed exclusion")
        XCTAssertTrue(dashboard.staticTexts["2 KB"].exists, "the saved space per folder")
        XCTAssertEqual(dashboard.staticTexts["overview.outOfBackup.caption"].text, "1 folder excluded")
        XCTAssertTrue(dashboard.descendants(matching: .any)["overview.daemon"].exists, "the daily scan card")
        XCTAssertTrue(dashboard.staticTexts["Inactive"].exists, "the daily scan pill")
        XCTAssertEqual(dashboard.staticTexts["status.nextScan"].text, "Next scan Off")
        XCTAssertTrue(dashboard.descendants(matching: .any)["overview.config"].exists, "the configuration card")
        XCTAssertTrue(dashboard.staticTexts["Valid"].exists, "the config validity")
        let version = dashboard.staticTexts
            .matching(NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", #"^Veiled \d+(\.\d+)*$"#, #"^Veiled \d+(\.\d+)*$"#)).firstMatch
        XCTAssertTrue(version.waitForExistence(timeout: 5), "the installed version")
        XCTAssertTrue(dashboard.descendants(matching: .any)["overview.progressBar"].exists, "the segmented progress bar")
        for header in ["Folder", "Path", "Space saved"] {
            XCTAssertTrue(dashboard.staticTexts[header].exists, "the \(header) column")
        }
        XCTAssertFalse(dashboard.staticTexts["Managed exclusions"].exists, "the old list is gone")
        XCTAssertFalse(dashboard.staticTexts["No exclusions are managed yet."].exists)
    }

    // Manage exclusions switches to the Exclusions pane.
    func testManageExclusionsSwitchesToTheExclusionsPane() throws {
        let app = Self.launchApp(["VEILED_AUTOMATION": "off"])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["overview.manageExclusions"].click()
        XCTAssertEqual(dashboard.staticTexts["dashboard.title"].value as? String, "Exclusions")
        XCTAssertTrue(dashboard.textFields["exclusions.search"].waitForExistence(timeout: 5))
    }

    // An invalid configuration is shown inside the Configuration card with a
    // Show in Finder action, and blocks the preview; a valid configuration
    // removes the block on the next reload.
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

    // Opening the dashboard reloads the data: a folder registered while it was
    // closed shows when it opens again.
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

        // Close the dashboard so the change is not observed live, then register the folder.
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

    // While the dashboard is visible, a change to the registry reloads the data
    // without recalculating the folder sizes: the new folder shows and the measured
    // one keeps its earlier size even though its content grew on disk.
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

        // The folder grows on disk and the registry changes while the dashboard is visible.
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

    /// Picks a folder in the open panel through Go to Folder. The path is pasted
    /// because typed keystrokes can drop the last character, and selecting the
    /// folder can confirm the panel before its button is reachable. Returns false
    /// when the panel is unreachable.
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

    /// A fresh data directory with an empty `core` folder, ready to be pointed at
    /// with `VEILED_CONFIG_DIR`.
    private static func makeDataDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory.appendingPathComponent("core"), withIntermediateDirectories: true)
        return directory
    }

    /// A folder with one file of the given size, so measuring it has a known result.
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

extension XCUIElementQuery {
    /// The first element that displays the given text, which macOS exposes as the
    /// element's value rather than its label.
    func matchingText(_ text: String) -> XCUIElement {
        matching(NSPredicate(format: "label == %@ OR value == %@", text, text)).firstMatch
    }

    /// The element carrying the given identifier. Long identifiers (a folder path)
    /// cannot go through the string subscript, which rejects them.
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
