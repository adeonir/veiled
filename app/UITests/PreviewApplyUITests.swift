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
        XCTAssertEqual(app.staticTexts["preview.group.new.count"].label, "1")
        XCTAssertEqual(app.staticTexts["preview.group.reapplied.count"].label, "1")
        XCTAssertEqual(app.staticTexts["preview.group.returned.count"].label, "1")

        XCTAssertFalse(app.staticTexts["preview.group.new.detail"].exists, "the diagnosis starts collapsed")
        app.descendants(matching: .any)["preview.group.new"].click()
        let detail = app.staticTexts["preview.group.new.detail"]
        XCTAssertTrue(detail.waitForExistence(timeout: 2), "expanding the group shows the diagnosis")
        XCTAssertTrue(detail.label.contains("node_modules"))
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

        let applied = app.descendants(matching: .any)["applied.frame"]
        XCTAssertTrue(applied.waitForExistence(timeout: 10), "confirming should land on the applied screen")
        XCTAssertEqual(app.staticTexts["applied.counts"].label, "2 applied, 1 returned")
        XCTAssertTrue(app.staticTexts["applied.group.new.detail"].label.contains("node_modules"))
        XCTAssertTrue(app.staticTexts["applied.group.reapplied.detail"].label.contains("/lost"))
        XCTAssertTrue(app.staticTexts["applied.group.returned.detail"].label.contains("/tmp"))

        XCTAssertEqual(app.staticTexts["status.lastScan"].label, "2 applied, 1 returned")
    }

    // MARK: Helpers

    /// Launches the app with the dashboard window open and the fixture as the
    /// data directory.
    private static func launchApp(fixture: Fixture) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["VEILED_UI_TEST"] = "1"
        app.launchEnvironment["VEILED_AUTOMATION"] = "off"
        app.launchEnvironment["VEILED_CONFIG_DIR"] = fixture.data.path
        app.launch()
        return app
    }

    /// Opens the preview window from the dashboard's preview action.
    private static func openPreview(in app: XCUIApplication) throws -> XCUIElement {
        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        let button = dashboard.buttons["status.previewScan"]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "the dashboard should offer the preview")
        button.click()
        let preview = app.descendants(matching: .any)["preview.frame"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        return preview
    }
}

/// A disposable scan folder and data directory for one test.
private struct Fixture {
    let root: URL
    let data: URL
    let scan: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "veiled-ui-\(UUID().uuidString)")
        data = root.appending(path: "data")
        scan = root.appending(path: "scan")
        let manager = FileManager.default
        try manager.createDirectory(at: data, withIntermediateDirectories: true)
        try manager.createDirectory(at: scan, withIntermediateDirectories: true)
        for name in ["node_modules", "lost", "tmp"] {
            try manager.createDirectory(at: scan.appending(path: name), withIntermediateDirectories: false)
        }

        // A legacy config whose search path is the fixture folder alone, and a
        // legacy registry holding the lost attribute and the unconfirmed entry.
        let roots = String(decoding: try JSONEncoder().encode([scan.path]), as: UTF8.self)
        try Data("search_paths = \(roots)\n".utf8).write(to: data.appending(path: "config.toml"))
        let registry = try JSONSerialization.data(withJSONObject: [
            "paths": [scan.appending(path: "lost").path, scan.appending(path: "tmp").path],
        ])
        try registry.write(to: data.appending(path: "registry.json"))
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: root)
    }
}
