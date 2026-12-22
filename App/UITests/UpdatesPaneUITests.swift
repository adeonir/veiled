import XCTest

@MainActor
final class UpdatesPaneUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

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

    private static func launchApp(_ environment: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["VEILED_UI_TEST"] = "1"
        for (key, value) in environment {
            app.launchEnvironment[key] = value
        }
        app.launch()
        return app
    }

    private static func dashboard(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["dashboard.frame"]
    }

    private static func wait(for label: String, on element: XCUIElement, timeout: TimeInterval = 5) {
        let start = Date()
        while element.label != label, Date().timeIntervalSince(start) < timeout {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
    }

    private static func wait(until condition: @escaping () -> Bool, timeout: TimeInterval = 5) {
        let start = Date()
        while !condition(), Date().timeIntervalSince(start) < timeout {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
    }
}
