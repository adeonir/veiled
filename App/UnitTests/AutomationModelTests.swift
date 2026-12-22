import XCTest
@testable import VeiledApp

@MainActor
final class AutomationModelTests: XCTestCase {
    func testLoadingReadsTheLoginItemOnce() async throws {
        let item = StubLoginItem(registered: true)
        let model = AutomationModel(loginItem: item)

        await model.loadIfNeeded()
        XCTAssertTrue(model.loginItemActive)

        await item.unregister()
        await model.loadIfNeeded()
        XCTAssertTrue(model.loginItemActive)
    }

    func testTurningLaunchAtLoginOnAndOff() async {
        let model = AutomationModel(loginItem: StubLoginItem())

        await model.setLoginItem(true)
        XCTAssertTrue(model.loginItemActive)

        await model.setLoginItem(false)
        XCTAssertFalse(model.loginItemActive)
        XCTAssertNil(model.loginItemError)
    }

    func testAFailedToggleIsReported() async {
        let off = AutomationModel(loginItem: RefusingLoginItem(registered: false))
        await off.setLoginItem(true)
        XCTAssertEqual(off.loginItemError, "Could not turn on launch at login")
        XCTAssertFalse(off.loginItemActive)

        let on = AutomationModel(loginItem: RefusingLoginItem(registered: true))
        await on.setLoginItem(false)
        XCTAssertEqual(on.loginItemError, "Could not turn off launch at login")
        XCTAssertTrue(on.loginItemActive)
    }

    func testTheUITestEnvironmentDrivesAStandInLoginItem() {
        XCTAssertTrue(AutomationModel.makeLoginItem(environment: ["VEILED_UI_TEST": "1"]) is StubLoginItem)
        XCTAssertTrue(AutomationModel.makeLoginItem(environment: [:]) is LiveLoginItem)
    }
}

private struct RefusingLoginItem: LoginItemControlling {
    struct Refusal: Error {}

    let registered: Bool

    func isRegistered() async -> Bool { registered }
    func register() async throws { throw Refusal() }
    func unregister() async throws { throw Refusal() }
}
