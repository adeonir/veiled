import XCTest
import VeiledCore
@testable import VeiledApp

/// The state the popover and the dashboard show, read from a home folder in the temporary directory.
@MainActor
final class AppStateTests: XCTestCase {
    private var home: TemporaryHome!

    override func setUp() async throws {
        home = try TemporaryHome()
    }

    override func tearDown() async throws {
        home.remove()
    }

    private func makeState(agent: any DailyAgentControlling = StubDailyAgent(registered: false)) -> AppState {
        AppState(agent: agent, store: home.store)
    }

    func testReloadPublishesTheStoredData() async throws {
        let folder = try home.project("first")
        try home.store.updateRegistry {
            $0.paths = [folder]
            $0.savedBytes = 4096
        }
        let summary = ScanSummary(date: Date(timeIntervalSince1970: 1_700_000_000), applied: 1, returned: 0)
        try home.store.saveScanSummary(summary)
        let state = makeState(agent: StubDailyAgent(registered: true))

        await state.reload()

        XCTAssertEqual(state.scanSummary, .summary(summary))
        XCTAssertEqual(state.impact.folderCount, 1)
        XCTAssertEqual(state.impact.savedBytes, 4096)
        XCTAssertEqual(state.overview.exclusions.map(\.path), [folder])
        XCTAssertTrue(state.overview.configValid)
        XCTAssertTrue(state.automation.isActive)
        XCTAssertNotNil(state.automation.nextRun)
    }

    func testReloadWithoutDataShowsNoScan() async {
        let state = makeState()

        await state.reload()

        XCTAssertEqual(state.scanSummary, .noScan)
        XCTAssertEqual(state.impact.folderCount, 0)
        XCTAssertNil(state.impact.savedBytes)
        XCTAssertEqual(state.automation, AutomationState(isActive: false, nextRun: nil))
    }

    func testReloadReportsAnInvalidConfigAndAnUnreadableSummary() async throws {
        try Data("{".utf8).write(to: home.config)
        try Data("{".utf8).write(to: home.data.appending(path: "core/scan.json"))
        let state = makeState()

        await state.reload()

        XCTAssertFalse(state.overview.configValid)
        XCTAssertNotNil(state.overview.configError)
        XCTAssertEqual(state.scanSummary, .unreadable)
    }

    func testARecordedScanWithAnErrorIsNotReportedAsJustApplied() {
        let state = makeState()
        let succeeded = ScanSummary(date: .now, applied: 1, returned: 0)
        state.record(succeeded)
        XCTAssertEqual(state.justApplied, succeeded)

        let failed = ScanSummary(date: .now, applied: 0, returned: 0, error: "denied")
        state.record(failed)

        XCTAssertEqual(state.scanSummary, .summary(failed))
        XCTAssertNil(state.justApplied)
    }

    func testTurningTheDailyScanOnAndOff() async {
        let state = makeState()

        await state.setAutomation(true)
        XCTAssertTrue(state.automation.isActive)
        XCTAssertNotNil(state.automation.nextRun)

        await state.setAutomation(false)
        XCTAssertEqual(state.automation, AutomationState(isActive: false, nextRun: nil))
        XCTAssertNil(state.agentError)
    }

    func testAFailedToggleOfTheDailyScanIsReported() async {
        let off = makeState(agent: RefusingDailyAgent(registered: false))
        await off.setAutomation(true)
        XCTAssertEqual(off.agentError, "Could not turn on the daily scan")
        XCTAssertFalse(off.automation.isActive)

        let on = makeState(agent: RefusingDailyAgent(registered: true))
        await on.setAutomation(false)
        XCTAssertEqual(on.agentError, "Could not turn off the daily scan")
        XCTAssertTrue(on.automation.isActive)
    }

    func testTheNextDailyRunIsAtThreeInTheMorning() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let evening = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 20)))

        let next = AppState.nextDailyRun(after: evening, calendar: calendar)

        XCTAssertEqual(next, calendar.date(from: DateComponents(year: 2026, month: 3, day: 11, hour: 3)))
    }
}

/// An agent the system refuses to change.
private struct RefusingDailyAgent: DailyAgentControlling {
    struct Refusal: Error {}

    let registered: Bool

    func isRegistered() async -> Bool { registered }
    func register() async throws { throw Refusal() }
    func unregister() async throws { throw Refusal() }
}
