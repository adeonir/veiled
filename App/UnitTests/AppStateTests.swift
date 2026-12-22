import XCTest
import VeiledCore
@testable import VeiledApp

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

    func testTheNextDailyRunMatchesTheBundledAgentSchedule() throws {
        let plist = try PropertyListSerialization.propertyList(
            from: Data(contentsOf: AgentService().plistURL), format: nil) as? [String: Any]
        let schedule = try XCTUnwrap(plist?["StartCalendarInterval"] as? [String: Int])
        XCTAssertEqual(Set(schedule.keys), ["Hour", "Minute"])

        let next = try XCTUnwrap(AppState.nextDailyRun(after: Date(timeIntervalSince1970: 1_700_000_000)))

        let shown = Calendar.current.dateComponents([.hour, .minute], from: next)
        XCTAssertEqual(shown.hour, schedule["Hour"])
        XCTAssertEqual(shown.minute, schedule["Minute"])
    }

    func testFailureDetailGroupsTheFoldersByReason() {
        let failures: [Reconfirmation.Failure] = [
            .init(path: "/p/a", reason: "denied"), .init(path: "/p/b", reason: "busy"), .init(path: "/p/c", reason: "denied"),
        ]
        let listed = ScanSummary(
            date: .now, applied: 0, returned: 0, error: ScanSummary.errorText(for: failures), failures: failures)

        XCTAssertEqual(ScanFailureText.headline(for: listed), "3 folders could not be changed")
        XCTAssertEqual(
            ScanFailureText.groups(of: failures),
            [.init(reason: "denied", paths: ["/p/a", "/p/c"]), .init(reason: "busy", paths: ["/p/b"])])
        XCTAssertNil(ScanFailureText.unlistedError(of: listed))
    }

    func testFailureDetailKeepsTheErrorTheFolderListDoesNotCover() {
        let failures: [Reconfirmation.Failure] = [.init(path: "/p/a", reason: "denied")]
        let unsaved = ScanSummary(
            date: .now, applied: 0, returned: 0, error: "/p/a: denied; could not save", failures: failures)
        let stopped = ScanSummary(date: .now, applied: 0, returned: 0, error: "the scan failed (exit code 3)")

        XCTAssertEqual(ScanFailureText.unlistedError(of: unsaved), "could not save")
        XCTAssertEqual(ScanFailureText.unlistedError(of: stopped), "the scan failed (exit code 3)")
        XCTAssertEqual(ScanFailureText.headline(for: stopped), "The last scan failed")
    }
}

private struct RefusingDailyAgent: DailyAgentControlling {
    struct Refusal: Error {}

    let registered: Bool

    func isRegistered() async -> Bool { registered }
    func register() async throws { throw Refusal() }
    func unregister() async throws { throw Refusal() }
}
