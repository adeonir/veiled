import XCTest

/// The updates pane observed through the dashboard window: the installed
/// version, the check button's states, and the PATH link option.
///
/// The popover opens from the menu bar item, which the test runner cannot reach
/// while the console session is locked; those surfaces are validated manually.
@MainActor
final class UpdatesPaneUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // The pane shows the installed version.
    func testPaneShowsTheInstalledVersion() throws {
        let app = Self.launchApp()
        defer { app.terminate() }

        let dashboard = Self.dashboard(in: app)
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["sidebar.item.updates"].click()
        let version = dashboard.descendants(matching: .any)["updates.version"]
        XCTAssertTrue(version.waitForExistence(timeout: 5), "the pane should show the installed version")
        XCTAssertTrue(version.text.hasPrefix("Veiled "), "the label should name the installed version, got \(version.text)")
    }

    // The check button starts in the initial state.
    func testCheckButtonStartsInTheInitialState() throws {
        let app = Self.launchApp()
        defer { app.terminate() }

        let dashboard = Self.dashboard(in: app)
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["sidebar.item.updates"].click()
        let button = dashboard.buttons["updates.check"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        XCTAssertEqual(button.label, "Check for Updates")
        XCTAssertTrue(button.isEnabled)
    }

    // The check button shows the checking state while the check runs.
    func testCheckButtonShowsTheCheckingStateWhileTheCheckRuns() throws {
        let app = Self.launchApp(["VEILED_UPDATE": "checking"])
        defer { app.terminate() }

        let dashboard = Self.dashboard(in: app)
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["sidebar.item.updates"].click()
        let button = dashboard.buttons["updates.check"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.click()
        Self.wait(for: "Checking…", on: button)
        XCTAssertEqual(button.label, "Checking…")
        XCTAssertFalse(button.isEnabled)
    }

    // The check button shows the up-to-date state when the check finds no newer
    // release; it does not install.
    func testCheckButtonShowsTheUpToDateStateAfterTheCheck() throws {
        let app = Self.launchApp(["VEILED_UPDATE": "upToDate"])
        defer { app.terminate() }

        let dashboard = Self.dashboard(in: app)
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["sidebar.item.updates"].click()
        let button = dashboard.buttons["updates.check"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.click()
        let status = dashboard.staticTexts["updates.upToDate"]
        XCTAssertTrue(status.waitForExistence(timeout: 5), "the card should say the app is up to date")
        XCTAssertEqual(button.label, "Check for Updates", "the check should be able to run again")
        XCTAssertTrue(button.isEnabled)
    }

    // The PATH link option activates the link when turned on and deactivates it
    // when turned off.
    func testPathLinkOptionActivatesAndDeactivatesTheLink() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let link = directory.appendingPathComponent("veiled").path

        let app = Self.launchApp(["VEILED_PATH_LINK": directory.path])
        defer { app.terminate() }

        let dashboard = Self.dashboard(in: app)
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["sidebar.item.updates"].click()
        let toggle = dashboard.descendants(matching: .any)["updates.pathLink"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertNil(try? FileManager.default.destinationOfSymbolicLink(atPath: link))

        toggle.click()
        Self.wait(until: { (try? FileManager.default.destinationOfSymbolicLink(atPath: link)) != nil })
        XCTAssertNotNil(
            try? FileManager.default.destinationOfSymbolicLink(atPath: link),
            "turning the option on should create the link"
        )

        toggle.click()
        Self.wait(until: { (try? FileManager.default.destinationOfSymbolicLink(atPath: link)) == nil })
        XCTAssertNil(
            try? FileManager.default.destinationOfSymbolicLink(atPath: link),
            "turning the option off should remove the link"
        )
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

    /// The dashboard window's root element.
    private static func dashboard(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["dashboard.frame"]
    }

    /// Waits until the element's label changes, since XCUIElement queries resolve
    /// at access time and a state change is asynchronous.
    private static func wait(for label: String, on element: XCUIElement, timeout: TimeInterval = 5) {
        let start = Date()
        while element.label != label, Date().timeIntervalSince(start) < timeout {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
    }

    /// Waits until the condition holds, for observations the app performs
    /// asynchronously (file-system effects of a toggle).
    private static func wait(until condition: @escaping () -> Bool, timeout: TimeInterval = 5) {
        let start = Date()
        while !condition(), Date().timeIntervalSince(start) < timeout {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
    }
}
