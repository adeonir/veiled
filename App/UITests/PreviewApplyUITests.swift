import XCTest

/// The preview and apply flow observed through the interface: the three change
/// groups with their expandable diagnosis, the confirmation that applies the
/// scan of the moment, and the final screen with what was actually applied.
///
/// The fixture seeds a legacy config and registry in a temporary data directory
/// passed through `VEILED_CONFIG_DIR`, so the app scans a disposable folder
/// instead of the tester's home.
@MainActor
final class PreviewApplyUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // The preview shows the three groups and the detailed diagnosis expands per group.
    func testPreviewShowsTheThreeGroupsAndExpandsTheDetails() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let app = Self.launchApp(fixture: fixture)
        defer { app.terminate() }

        let preview = try Self.openPreview(in: app)

        XCTAssertTrue(app.descendants(matching: .any)["preview.group.new"].exists, "the new exclusions group should show")
        XCTAssertTrue(app.descendants(matching: .any)["preview.group.reapplied"].exists, "the re-applications group should show")
        XCTAssertTrue(app.descendants(matching: .any)["preview.group.returned"].exists, "the returns to backup group should show")
        XCTAssertEqual(app.staticTexts["preview.group.new.count"].text, "1")
        XCTAssertEqual(app.staticTexts["preview.group.reapplied.count"].text, "1")
        XCTAssertEqual(app.staticTexts["preview.group.returned.count"].text, "1")

        XCTAssertFalse(app.staticTexts["preview.group.new.detail"].exists, "the diagnosis starts collapsed")
        app.descendants(matching: .any)["preview.group.new"].click()
        let detail = app.staticTexts["preview.group.new.detail"]
        XCTAssertTrue(detail.waitForExistence(timeout: 2), "expanding the group shows the diagnosis")
        XCTAssertTrue(detail.text.contains("node_modules"))
    }

    // While the flow runs it shows the progress state: the scanning state until the
    // scan completes into the preview, then the applying state until it applies.
    func testTheFlowShowsTheScanningAndApplyingStatesWhileItRuns() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let app = Self.launchApp(fixture: fixture, environment: ["VEILED_SCAN_DELAY": "4000"])
        defer { app.terminate() }

        _ = try Self.openPreview(in: app)
        let scanning = app.staticTexts["preview.scanning.headline"]
        XCTAssertTrue(scanning.waitForExistence(timeout: 3), "the flow shows the scanning state while the scan runs")
        XCTAssertEqual(scanning.text, "Scanning folders…")
        XCTAssertEqual(app.staticTexts["preview.scanning.body"].text, "Checking folders and Git ignore rules. This may take a while.")
        XCTAssertFalse(app.staticTexts["preview.applying.headline"].exists, "applying comes after the scan")

        let group = app.descendants(matching: .any)["preview.group.new"]
        XCTAssertTrue(group.waitForExistence(timeout: 10), "the scan completes into the preview")

        app.buttons["preview.apply"].click()
        let applying = app.staticTexts["preview.applying.headline"]
        XCTAssertTrue(applying.waitForExistence(timeout: 3), "the flow shows the applying state while it applies")
        XCTAssertEqual(applying.text, "Applying changes…")
        XCTAssertEqual(app.staticTexts["preview.applying.body"].text, "Please keep Veiled open while changes are applied.")

        XCTAssertTrue(
            app.staticTexts["applied.counts"].waitForExistence(timeout: 10),
            "the applying state lasts until the flow completes"
        )
    }

    // Confirming runs the scan again and applies the result of the moment with no
    // second confirmation; the final screen lists what was actually applied, and
    // the dashboard shows the summary the state file now holds.
    func testConfirmingAppliesTheScanAndShowsWhatWasApplied() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let app = Self.launchApp(fixture: fixture)
        defer { app.terminate() }

        let preview = try Self.openPreview(in: app)
        app.buttons["preview.apply"].click()

        let applied = app.staticTexts["applied.counts"]
        XCTAssertTrue(applied.waitForExistence(timeout: 10), "confirming should land on the applied screen")
        XCTAssertEqual(app.staticTexts["applied.counts"].text, "2 applied, 1 returned")
        XCTAssertTrue(app.staticTexts["applied.group.new.detail"].text.contains("node_modules"))
        XCTAssertTrue(app.staticTexts["applied.group.reapplied.detail"].text.contains("/lost"))
        XCTAssertTrue(app.staticTexts["applied.group.returned.detail"].text.contains("/tmp"))

        XCTAssertEqual(app.staticTexts["status.lastScan"].text, "2 folders excluded, 1 returned to backup")
    }

    // When the scan cannot update some folders, the final screen shows the partial
    // result: the counts of what applied and the folders that could not be updated.
    func testTheFinalScreenShowsThePartialResultWhenSomeFoldersCouldNotBeUpdated() throws {
        let fixture = try Fixture(unwritable: "node_modules")
        defer { fixture.cleanUp() }
        let app = Self.launchApp(fixture: fixture)
        defer { app.terminate() }

        _ = try Self.openPreview(in: app)
        app.buttons["preview.apply"].click()

        let headline = app.staticTexts["applied.partial.headline"]
        XCTAssertTrue(headline.waitForExistence(timeout: 10), "the final screen shows the partial result")
        XCTAssertEqual(headline.text, "Some folders could not be updated")
        XCTAssertEqual(app.staticTexts["applied.partial.body"].text, "0 folders updated. 1 folder could not be excluded.")

        XCTAssertFalse(app.staticTexts["applied.partial.failure"].exists, "the folders start behind the review action")
        app.buttons["applied.partial.review"].click()
        let failure = app.staticTexts["applied.partial.failure"]
        XCTAssertTrue(failure.waitForExistence(timeout: 2), "the review shows the folder that could not be updated")
        XCTAssertTrue(failure.text.contains(fixture.scan.appending(path: "node_modules").path))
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

    /// Opens the preview window from the dashboard's preview action.
    private static func openPreview(in app: XCUIApplication) throws -> XCUIElement {
        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        let button = dashboard.buttons["overview.previewScan"]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "the dashboard should offer the preview")
        button.click()
        let preview = app.descendants(matching: .any)["preview.frame"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        return preview
    }
}

/// A disposable scan folder and data directory for one test. A fixture with an
/// `unwritable` folder registers it and makes it read-only, so re-applying its
/// exclusion fails and the scan ends with a partial result.
private struct Fixture {
    let root: URL
    let data: URL
    let scan: URL

    init(unwritable: String? = nil) throws {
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
