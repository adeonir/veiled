import Darwin
import XCTest

/// The preview and apply flow observed through the interface: the sheet over the
/// Overview with its table grouped by change, the checkboxes that narrow the
/// selection, the apply of the scan of the moment, and the partial result.
///
/// The fixture seeds a legacy config and registry in a temporary data directory
/// passed through `VEILED_CONFIG_DIR`, so the app scans a disposable folder
/// instead of the tester's home.
@MainActor
final class PreviewApplyUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // The sheet shows the title, the caption with the count, the three section
    // rows, and the footer count of the selection.
    func testTheSheetListsTheChangesGroupedBySection() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let app = Self.launchApp(fixture: fixture)
        defer { app.terminate() }

        try Self.openPreview(in: app)

        XCTAssertEqual(
            app.staticTexts["preview.caption"].text, "The scan found 3 changes. Uncheck a folder to skip it.")
        XCTAssertEqual(app.staticTexts["preview.section.exclude"].text, "Exclude from backup")
        XCTAssertEqual(app.staticTexts["preview.section.reapply"].text, "Reapply exclusion")
        XCTAssertEqual(app.staticTexts["preview.section.return"].text, "Return to backup")
        XCTAssertEqual(app.staticTexts["preview.count"].text, "3 of 3 changes selected")
        XCTAssertEqual(app.checkBoxes.matching(NSPredicate(format: "identifier BEGINSWITH 'preview.check.'")).count, 3)
        for name in ["node_modules", "lost", "tmp"] {
            XCTAssertEqual(app.checkBoxes["preview.check.\(name)"].value as? Int, 1, "a change starts checked")
        }
    }

    // Unchecking a change updates the footer count, and applying leaves the
    // unchecked change as it was.
    func testUncheckingAChangeUpdatesTheCountAndSkipsItOnApply() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let app = Self.launchApp(fixture: fixture)
        defer { app.terminate() }

        try Self.openPreview(in: app)
        app.checkBoxes["preview.check.node_modules"].click()
        XCTAssertEqual(app.staticTexts["preview.count"].text, "2 of 3 changes selected")

        app.buttons["preview.apply"].click()

        XCTAssertTrue(app.descendants(matching: .any)["preview.frame"].waitForNonExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["dashboard.subtitle"].text, "Last scan applied 2 changes · Just now")
        let excluded = app.descendants(matching: .any)["lastScan.excluded"]
        XCTAssertTrue(excluded.staticTexts["lost"].waitForExistence(timeout: 5), "the reapplied folder left the backup")
        XCTAssertFalse(excluded.staticTexts["node_modules"].exists, "the unchecked folder is not listed")
        XCTAssertTrue(app.descendants(matching: .any)["lastScan.included"].staticTexts["tmp"].exists)
        XCTAssertFalse(fixture.isExcluded("node_modules"), "the unchecked change stays untouched")
        XCTAssertTrue(fixture.isExcluded("lost"))
    }

    // While the flow runs it shows the scanning state until the preview is ready,
    // then the applying progress until the flow completes.
    func testTheFlowShowsTheScanningAndApplyingStatesWhileItRuns() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let app = Self.launchApp(fixture: fixture, environment: ["VEILED_SCAN_DELAY": "4000"])
        defer { app.terminate() }

        try Self.openPreview(in: app, waitingForChanges: false)
        let scanning = app.staticTexts["preview.scanning.headline"]
        XCTAssertTrue(scanning.waitForExistence(timeout: 3), "the flow shows the scanning state while the scan runs")
        XCTAssertEqual(scanning.text, "Scanning folders…")

        let apply = app.buttons["preview.apply"]
        XCTAssertTrue(apply.waitForExistence(timeout: 10), "the scan completes into the preview")
        apply.click()
        let applying = app.staticTexts["preview.applying.headline"]
        XCTAssertTrue(applying.waitForExistence(timeout: 3), "the footer shows the progress while it applies")
        XCTAssertTrue(applying.text.hasPrefix("Applying 0 of 3"), "got \(applying.text)")
        XCTAssertFalse(app.buttons["preview.apply"].isEnabled, "the controls disable while applying")
        XCTAssertFalse(app.buttons["preview.cancel"].isEnabled)

        XCTAssertTrue(
            app.descendants(matching: .any)["preview.frame"].waitForNonExistence(timeout: 10),
            "the sheet closes when the flow completes")
    }

    // Applying runs the scan again with no second confirmation, closes the sheet,
    // and the Overview header reports the result.
    func testApplyingClosesTheSheetAndTheHeaderReportsTheResult() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let app = Self.launchApp(fixture: fixture)
        defer { app.terminate() }

        try Self.openPreview(in: app)
        app.buttons["preview.apply"].click()

        XCTAssertTrue(app.descendants(matching: .any)["preview.frame"].waitForNonExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["dashboard.subtitle"].text, "Last scan applied 3 changes · Just now")
        XCTAssertFalse(app.descendants(matching: .any)["preview.frame"].exists, "the sheet closes")
        let excluded = app.descendants(matching: .any)["lastScan.excluded"]
        XCTAssertTrue(excluded.staticTexts["node_modules"].waitForExistence(timeout: 5), "the new folder left the backup")
        XCTAssertTrue(excluded.staticTexts["lost"].exists, "the reapplied folder left the backup")
        XCTAssertTrue(app.descendants(matching: .any)["lastScan.included"].staticTexts["tmp"].exists)
    }

    // Cancel closes the sheet without applying.
    func testCancelClosesWithoutApplying() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let app = Self.launchApp(fixture: fixture)
        defer { app.terminate() }

        try Self.openPreview(in: app)
        app.buttons["preview.cancel"].click()

        XCTAssertTrue(app.descendants(matching: .any)["preview.frame"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(fixture.isExcluded("lost"))
        XCTAssertEqual(app.staticTexts["status.noScan"].text, "No scan has run")
    }

    // A scan with nothing to change shows the empty state with one Done button.
    func testNoChangesShowsTheEmptyStateWithDone() throws {
        let fixture = try Fixture(empty: true)
        defer { fixture.cleanUp() }
        let app = Self.launchApp(fixture: fixture)
        defer { app.terminate() }

        try Self.openPreview(in: app, waitingForChanges: false)

        XCTAssertTrue(app.staticTexts["preview.empty.headline"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["preview.empty.headline"].text, "No Changes Needed")
        XCTAssertEqual(app.staticTexts["preview.empty.body"].text, "Every folder already matches your rules.")
        XCTAssertFalse(app.buttons["preview.apply"].exists)
        app.buttons["preview.done"].click()
        XCTAssertTrue(app.descendants(matching: .any)["preview.frame"].waitForNonExistence(timeout: 5))
    }

    // When the apply cannot update a folder, the sheet shows the partial result
    // with the failed folder and its reason.
    func testThePartialResultShowsTheFailedFolderAndOffersTryAgain() throws {
        let fixture = try Fixture(unwritable: "node_modules")
        defer { fixture.cleanUp() }
        let app = Self.launchApp(fixture: fixture)
        defer { app.terminate() }

        try Self.openPreview(in: app)
        app.buttons["preview.apply"].click()

        let headline = app.staticTexts["partial.headline"]
        XCTAssertTrue(headline.waitForExistence(timeout: 10), "the sheet shows the partial result")
        XCTAssertEqual(headline.text, "Some Changes Could Not Be Applied")
        XCTAssertEqual(
            app.staticTexts["partial.body"].text,
            "0 of 1 changes were applied. Veiled could not change the folder below. Check that it has Full Disk Access and try again.")
        XCTAssertTrue(app.staticTexts["partial.failure"].exists, "the failed folder shows its reason")
        XCTAssertTrue(app.buttons["partial.tryAgain"].exists)

        app.buttons["partial.tryAgain"].click()
        XCTAssertTrue(
            app.staticTexts["partial.headline"].waitForExistence(timeout: 10), "Try Again reruns the apply and fails again here")
        app.buttons["preview.done"].click()
        XCTAssertTrue(app.descendants(matching: .any)["preview.frame"].waitForNonExistence(timeout: 5))
    }

    // MARK: Helpers

    /// Launches the app with the dashboard window open and the fixture as the
    /// data directory.
    private static func launchApp(
        fixture: Fixture, environment: [String: String] = [:]
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["VEILED_UI_TEST"] = "1"
        app.launchEnvironment["VEILED_AUTOMATION"] = "off"
        app.launchEnvironment["VEILED_CONFIG_DIR"] = fixture.data.path
        for (key, value) in environment {
            app.launchEnvironment[key] = value
        }
        app.launch()
        return app
    }

    /// Opens the scan sheet from the dashboard's preview action, and waits for the
    /// changes unless the test observes the scan itself.
    private static func openPreview(in app: XCUIApplication, waitingForChanges: Bool = true) throws {
        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        let button = dashboard.buttons["overview.previewScan"]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "the dashboard should offer the preview")
        button.click()
        XCTAssertTrue(app.descendants(matching: .any)["preview.frame"].waitForExistence(timeout: 5))
        if waitingForChanges {
            XCTAssertTrue(app.buttons["preview.apply"].waitForExistence(timeout: 10), "the preview should be ready")
        }
    }
}

/// A disposable scan folder and data directory for one test. A fixture with an
/// `unwritable` folder registers it and makes it read-only, so re-applying its
/// exclusion fails and the scan ends with a partial result.
private struct Fixture {
    let root: URL
    let data: URL
    let scan: URL

    func isExcluded(_ name: String) -> Bool {
        getxattr(scan.appending(path: name).path, "com.apple.metadata:com_apple_backup_excludeItem", nil, 0, 0, 0) >= 0
    }

    init(unwritable: String? = nil, empty: Bool = false) throws {
        root = FileManager.default.temporaryDirectory.appending(path: "veiled-ui-\(UUID().uuidString)")
        data = root.appending(path: "data")
        scan = root.appending(path: "scan")
        let manager = FileManager.default
        try manager.createDirectory(at: data, withIntermediateDirectories: true)
        try manager.createDirectory(at: scan, withIntermediateDirectories: true)

        // A legacy config whose search path is the fixture folder alone, and a
        // legacy registry holding the lost attribute and the unconfirmed entry.
        let roots = [scan.path].map { "\"\($0)\"" }.joined(separator: ", ")
        try Data("search_paths = [\(roots)]\n".utf8).write(to: data.appending(path: "config.toml"))
        if empty { return }
        if let unwritable {
            let folder = scan.appending(path: unwritable)
            try manager.createDirectory(at: folder, withIntermediateDirectories: false)
            try manager.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
            try Self.seedRegistry([folder.path], in: data)
        } else {
            for name in ["node_modules", "lost", "tmp"] {
                try manager.createDirectory(at: scan.appending(path: name), withIntermediateDirectories: false)
            }
            try Self.seedRegistry([scan.appending(path: "lost").path, scan.appending(path: "tmp").path], in: data)
        }
    }

    private static func seedRegistry(_ paths: [String], in data: URL) throws {
        let registry = try JSONSerialization.data(withJSONObject: ["paths": paths])
        try registry.write(to: data.appending(path: "registry.json"))
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: root)
    }
}
