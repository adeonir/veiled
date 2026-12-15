import AppKit
import Darwin
import XCTest

/// The panes' empty and failure states observed through the dashboard window:
/// the copy each state shows and the action it offers.
@MainActor
final class PaneStateUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // Without exclusions, the Exclusions pane shows the empty state with the
    // action that adds a folder.
    func testExclusionsPaneShowsTheNoFoldersExcludedState() throws {
        let fixture = try StateFixture()
        defer { fixture.cleanUp() }
        try fixture.seedRegistry(paths: [])
        try fixture.seedConfig(rules: [])

        let app = Self.launchApp(["VEILED_CONFIG_DIR": fixture.configPath])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["sidebar.item.exclusions"].click()
        XCTAssertTrue(
            dashboard.staticTexts["No folders excluded"].waitForExistence(timeout: 5),
            "the empty exclusions state should name what is missing"
        )
        XCTAssertTrue(
            dashboard.staticTexts["Add a folder with + or drag one from Finder."].exists,
            "the empty exclusions state should say where folders come from"
        )
        XCTAssertTrue(dashboard.buttons["exclusions.plus"].exists, "the footer should offer adding a folder")
        XCTAssertTrue(dashboard.staticTexts["Drag a folder from Finder here"].exists, "the drop area should say what it takes")
    }

    // A search without a match shows the empty search state naming the term, with
    // the filtered count, and clearing the search lists the exclusions again.
    func testSearchWithoutAMatchShowsTheNoMatchingFoldersState() throws {
        let fixture = try StateFixture()
        defer { fixture.cleanUp() }
        let alpha = try fixture.folder("alpha-project")
        try fixture.seedRegistry(paths: [alpha])
        try fixture.seedConfig(rules: [])

        let app = Self.launchApp(["VEILED_CONFIG_DIR": fixture.configPath])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["sidebar.item.exclusions"].click()
        let search = dashboard.textFields["exclusions.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5), "the pane should offer a search field")
        Self.type("archive", into: search)

        XCTAssertTrue(
            dashboard.staticTexts["No Results for archive"].waitForExistence(timeout: 5),
            "a search without a match should name the term"
        )
        XCTAssertTrue(
            dashboard.staticTexts["Check the spelling or try a new search."].exists,
            "the empty search state should suggest what to do"
        )
        XCTAssertTrue(dashboard.staticTexts["0 of 1 folders"].exists, "the footer should count the matches out of all")

        search.typeKey("a", modifierFlags: .command)
        search.typeKey(.delete, modifierFlags: [])
        XCTAssertTrue(
            dashboard.staticTexts["alpha-project"].waitForExistence(timeout: 5),
            "clearing the search should list the exclusions again"
        )
        XCTAssertFalse(dashboard.staticTexts["No Results for archive"].exists, "the state should go once the search is cleared")
    }

    // Without custom rules, the Rules pane shows the empty state with the action
    // that starts a new rule.
    func testRulesPaneShowsTheNoCustomRulesState() throws {
        let fixture = try StateFixture()
        defer { fixture.cleanUp() }
        try fixture.seedRegistry(paths: [])
        try fixture.seedConfig(rules: [])

        let app = Self.launchApp(["VEILED_CONFIG_DIR": fixture.configPath])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["sidebar.item.rules"].click()
        XCTAssertTrue(
            dashboard.staticTexts["No custom rules"].waitForExistence(timeout: 5),
            "the empty rules state should name what is missing"
        )
        XCTAssertTrue(
            dashboard.staticTexts["Create a rule to find folders by name."].exists,
            "the empty rules state should say what a rule does"
        )
        XCTAssertTrue(dashboard.buttons["New Rule"].exists, "the empty rules state should offer creating a rule")
    }

    // With the daily scan off, the Automation pane shows the state and the action
    // that turns it on.
    func testAutomationPaneShowsTheDailyScanOffState() throws {
        let fixture = try StateFixture()
        defer { fixture.cleanUp() }
        try fixture.seedRegistry(paths: [])
        try fixture.seedConfig(rules: [])

        let app = Self.launchApp(["VEILED_CONFIG_DIR": fixture.configPath, "VEILED_AUTOMATION": "off"])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["sidebar.item.automation"].click()
        XCTAssertTrue(
            dashboard.staticTexts["Daily scan is off"].waitForExistence(timeout: 5),
            "the automation pane should say the daily scan is off"
        )
        XCTAssertTrue(
            dashboard.staticTexts["Turn it on to scan automatically every day."].exists,
            "the state should say what turning it on does"
        )

        let turnOn = dashboard.buttons["Turn On"]
        XCTAssertTrue(turnOn.exists, "the state should offer turning the daily scan on")
        turnOn.click()

        Self.awaitDisappearance(of: dashboard.staticTexts["Daily scan is off"])
        let toggle = app.descendants(matching: .any)["automation.dailyScan"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "the pane keeps the daily scan toggle")
        XCTAssertTrue(Self.isOn(toggle), "turning the daily scan on activates the agent")
    }

    // An exclusion that cannot be updated shows the error state, and the
    // exclusion stays unchanged in the list, the registry, and the attribute.
    func testExclusionThatCannotBeUpdatedShowsTheErrorStateAndKeepsTheExclusion() throws {
        let fixture = try StateFixture()
        defer { fixture.cleanUp() }
        let locked = try fixture.folder("locked-project")
        try fixture.makeImmutable(locked)
        try fixture.seedRegistry(paths: [])
        try fixture.seedConfig(rules: [])

        let app = Self.launchApp([
            "VEILED_CONFIG_DIR": fixture.configPath,
            "VEILED_OPEN_PANEL_DIR": fixture.panelPath,
        ])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["sidebar.item.exclusions"].click()
        dashboard.buttons["exclusions.add"].click()
        XCTAssertTrue(Self.chooseInOpenPanel(app, name: "locked-project"), "the dialog should let the test pick the folder")

        XCTAssertTrue(
            dashboard.staticTexts["Could not update locked-project"].waitForExistence(timeout: 10),
            "an exclusion that cannot be updated should show the error state"
        )
        XCTAssertTrue(
            dashboard.staticTexts["The exclusion was not changed. Check that Veiled has Full Disk Access and try again."].exists,
            "the error state should say the exclusion was not changed"
        )
        XCTAssertTrue(dashboard.buttons["Try Again"].exists, "the error state should offer retrying")
        XCTAssertTrue(dashboard.buttons["Cancel"].exists, "the error state should offer dismissing it")

        XCTAssertFalse(dashboard.staticTexts["locked-project"].exists, "the refused folder should not join the list")
        XCTAssertEqual(try fixture.readRegistryPaths(), [], "the refused folder should not join the registry")
        XCTAssertFalse(fixture.isExcluded(locked), "the refused folder should keep no exclusion attribute")
    }

    // A rule that cannot be saved shows the error state, and the saved rules stay
    // unchanged.
    func testRuleThatCannotBeSavedShowsTheErrorStateAndKeepsTheRule() throws {
        let fixture = try StateFixture()
        defer { fixture.cleanUp() }
        try fixture.seedRegistry(paths: [])
        try fixture.seedConfig(rules: [])
        try fixture.makeConfigUnwritable()

        let app = Self.launchApp(["VEILED_CONFIG_DIR": fixture.configPath])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["sidebar.item.rules"].click()
        dashboard.buttons["rules.new"].click()

        let nameField = dashboard.textFields["rules.nameField"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5), "the rule form should carry the name field")
        nameField.click()
        nameField.typeText("tmp")
        dashboard.buttons["rules.save"].click()

        XCTAssertTrue(
            dashboard.staticTexts["Could not save rule"].waitForExistence(timeout: 10),
            "a rule that cannot be saved should show the error state"
        )
        XCTAssertTrue(
            dashboard.staticTexts["Your changes were not saved. Try again."].exists,
            "the error state should say the changes were not saved"
        )
        XCTAssertTrue(dashboard.buttons["Try Again"].exists, "the error state should offer retrying")
        XCTAssertTrue(dashboard.buttons["Cancel"].exists, "the error state should offer dismissing it")

        XCTAssertTrue(try fixture.readRules().isEmpty, "the saved rules should stay unchanged")
    }

    // A failed update check shows the error state with the retry action and
    // returns the check button to its initial state so it can run again.
    func testFailedUpdateCheckShowsTheErrorStateAndReturnsTheButtonToTheInitialState() throws {
        let fixture = try StateFixture()
        defer { fixture.cleanUp() }
        try fixture.seedRegistry(paths: [])
        try fixture.seedConfig(rules: [])

        let app = Self.launchApp(["VEILED_CONFIG_DIR": fixture.configPath, "VEILED_UPDATE": "failure"])
        defer { app.terminate() }

        let dashboard = app.dashboard()
        XCTAssertTrue(dashboard.waitForExistence(timeout: 5))
        dashboard.buttons["sidebar.item.updates"].click()
        let check = dashboard.buttons["updates.check"]
        XCTAssertTrue(check.waitForExistence(timeout: 5))
        check.click()

        XCTAssertTrue(
            dashboard.staticTexts["Could not check for updates"].waitForExistence(timeout: 10),
            "a failed check should show the error state"
        )
        XCTAssertTrue(
            dashboard.staticTexts["Check your connection and try again."].exists,
            "the error state should say what to do"
        )
        XCTAssertTrue(dashboard.buttons["Try Again"].exists, "the error state should offer retrying")
        XCTAssertTrue(dashboard.buttons["Cancel"].exists, "the error state should offer dismissing it")
        XCTAssertEqual(check.label, "Check for Updates", "the button should return to its initial state")
        XCTAssertTrue(check.isEnabled, "the check should be able to run again")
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

    /// The toggle's state, which macOS reports as a checkbox value rather than a
    /// switch's string.
    private static func isOn(_ toggle: XCUIElement) -> Bool {
        if let number = toggle.value as? NSNumber { return number.boolValue }
        return (toggle.value as? String) == "1"
    }

    /// Pastes into the field so the value is exact: typed keystrokes can drop the
    /// last character when SwiftUI updates the binding as they arrive.
    private static func type(_ text: String, into field: XCUIElement) {
        field.click()
        field.typeKey("a", modifierFlags: .command)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        field.typeKey("v", modifierFlags: .command)
        let matches = NSPredicate(format: "value == %@", text)
        let expectation = XCTNSPredicateExpectation(predicate: matches, object: field)
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: 5), .completed, "the field took \(text)")
    }

    /// Picks a folder in the open panel: the folder's row in the list, then the
    /// panel's confirm button. Returns false when the panel is unreachable.
    private static func chooseInOpenPanel(_ app: XCUIApplication, name: String) -> Bool {
        let sheet = app.sheets.firstMatch
        guard sheet.waitForExistence(timeout: 10) else { return false }
        let row = sheet.textFields.matching(NSPredicate(format: "value == %@", name)).firstMatch
        guard row.waitForExistence(timeout: 5) else { return false }
        row.click()
        let open = sheet.buttons["Open"].exists
            ? sheet.buttons["Open"]
            : (sheet.buttons["Choose"].exists ? sheet.buttons["Choose"] : sheet.buttons["OKButton"])
        guard open.waitForExistence(timeout: 5) else { return false }
        open.click()
        return true
    }
}

/// A redirected data directory for the app, so the states are observed on seeded
/// data and the person's own exclusions are never touched.
private final class StateFixture {
    let configPath: String
    private let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("veiled-state-\(UUID().uuidString)", isDirectory: true)
        let config = root.appendingPathComponent("config", isDirectory: true)
        try FileManager.default.createDirectory(at: config.appendingPathComponent("core"), withIntermediateDirectories: true)
        configPath = config.path
    }

    /// The folder the open panel starts in, holding the fixture's folders.
    var panelPath: String { root.path }

    /// A folder with one file, as the person's development folders hold.
    func folder(_ name: String) throws -> String {
        let url = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try Data("contents".utf8).write(to: url.appendingPathComponent("file.txt"))
        return url.path
    }

    func seedRegistry(paths: [String]) throws {
        let data = try JSONSerialization.data(withJSONObject: ["paths": paths])
        try data.write(to: URL(fileURLWithPath: configPath).appendingPathComponent("core/registry.json"))
    }

    func seedConfig(rules: [[String: Any]]) throws {
        let object: [String: Any] = ["config_version": 2, "rules": rules]
        let data = try JSONSerialization.data(withJSONObject: object)
        try data.write(to: URL(fileURLWithPath: configPath).appendingPathComponent("core/config.json"))
    }

    func readRegistryPaths() throws -> [String] {
        let url = URL(fileURLWithPath: configPath).appendingPathComponent("core/registry.json")
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        return object?["paths"] as? [String] ?? []
    }

    func readRules() throws -> [Any] {
        let url = URL(fileURLWithPath: configPath).appendingPathComponent("core/config.json")
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        return object?["rules"] as? [Any] ?? []
    }

    /// Refuses the exclusion attribute the way an item the person cannot change does.
    func makeImmutable(_ path: String) throws {
        guard chflags(path, UInt32(UF_IMMUTABLE)) == 0 else { throw POSIXError(.EIO) }
    }

    /// Makes the app's data folder refuse writes, so a config save cannot land.
    func makeConfigUnwritable() throws {
        guard chmod(configPath + "/core", 0o555) == 0 else { throw POSIXError(.EIO) }
    }

    func isExcluded(_ path: String) -> Bool {
        getxattr(path, "com.apple.metadata:com_apple_backup_excludeItem", nil, 0, 0, 0) >= 0
    }

    func cleanUp() {
        chmod(configPath + "/core", 0o755)
        chflags(root.appendingPathComponent("locked-project").path, 0)
        try? FileManager.default.removeItem(at: root)
    }
}
