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
}

extension XCUIApplication {
    /// The dashboard window's root element.
    func dashboard() -> XCUIElement {
        descendants(matching: .any)["dashboard.frame"]
    }
}
