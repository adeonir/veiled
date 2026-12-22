import Darwin
import XCTest
import VeiledCore
@testable import VeiledApp

/// The preview and apply flow on a home folder in the temporary directory.
@MainActor
final class ScanFlowTests: XCTestCase {
    private var home: TemporaryHome!
    private var state: AppState!
    private var flow: ScanFlow!
    private var locked: [String] = []

    override func setUp() async throws {
        home = try TemporaryHome()
        state = AppState(agent: StubDailyAgent(registered: false), store: home.store)
        flow = ScanFlow(state: state)
    }

    override func tearDown() async throws {
        home.remove(unlocking: locked)
    }

    private func makeImmutable(_ path: String) {
        XCTAssertEqual(chflags(path, UInt32(UF_IMMUTABLE)), 0)
        locked.append(path)
    }

    func testAScanThatSucceedsExcludesTheFolders() async throws {
        let folders = [try home.project("first"), try home.project("second")]
        await flow.load()
        XCTAssertEqual(flow.phase, .preview)
        XCTAssertEqual(flow.changes.map(\.path), folders)

        let completed = await flow.apply()

        XCTAssertTrue(completed)
        XCTAssertTrue(folders.allSatisfy(TimeMachine.isExcluded))
        let saved = try XCTUnwrap(try home.store.loadScanSummary())
        XCTAssertEqual(saved.applied, 2)
        XCTAssertNil(saved.error)
        XCTAssertEqual(state.justApplied?.applied, 2)
    }

    func testAScanThatFailsPartiallyKeepsTheFailedFolderForARetry() async throws {
        let first = try home.project("first")
        let second = try home.project("second")
        await flow.load()
        makeImmutable(second)

        let completed = await flow.apply()

        XCTAssertFalse(completed)
        guard case .partial(let applied, let total, let failures) = flow.phase else {
            return XCTFail("expected a partial result, got \(flow.phase)")
        }
        XCTAssertEqual(applied, 1)
        XCTAssertEqual(total, 2)
        XCTAssertEqual(failures.map(\.path), [second])
        XCTAssertEqual(flow.changes.map(\.path), [second])
        XCTAssertTrue(TimeMachine.isExcluded(first))
        let saved = try XCTUnwrap(try home.store.loadScanSummary())
        XCTAssertEqual(saved.applied, 1)
        XCTAssertNotNil(saved.error)
        XCTAssertEqual(saved.failures.map(\.path), [second])
        XCTAssertNil(state.justApplied)

        XCTAssertEqual(chflags(second, 0), 0)
        let retried = await flow.apply()

        XCTAssertTrue(retried)
        XCTAssertTrue(TimeMachine.isExcluded(second))
        XCTAssertNil(try home.store.loadScanSummary()?.error)
    }

    func testAScanThatFailsEntirelyRecordsTheError() async throws {
        let folder = try home.project("first")
        await flow.load()
        try Data("{".utf8).write(to: home.config)

        let completed = await flow.apply()

        XCTAssertFalse(completed)
        guard case .failed(let message) = flow.phase else {
            return XCTFail("expected a failure, got \(flow.phase)")
        }
        XCTAssertFalse(TimeMachine.isExcluded(folder))
        let saved = try XCTUnwrap(try home.store.loadScanSummary())
        XCTAssertEqual(saved.applied, 0)
        XCTAssertEqual(saved.error, message)
        XCTAssertNil(state.justApplied)
    }

    func testAPreviewThatCannotReadTheConfigFails() async throws {
        try Data("{".utf8).write(to: home.config)

        await flow.load()

        guard case .failed = flow.phase else { return XCTFail("expected a failure, got \(flow.phase)") }
        XCTAssertNil(try home.store.loadScanSummary(), "a preview records nothing")
    }

    func testAnUncheckedFolderStaysInTheBackup() async throws {
        let first = try home.project("first")
        let second = try home.project("second")
        await flow.load()
        flow.setSelected(flow.changes[1], false)
        XCTAssertEqual(flow.selectedCount, 1)

        let completed = await flow.apply()

        XCTAssertTrue(completed)
        XCTAssertTrue(TimeMachine.isExcluded(first))
        XCTAssertFalse(TimeMachine.isExcluded(second))
    }

    func testAPreviewWithNothingToDoHasNoChanges() async {
        await flow.load()

        XCTAssertEqual(flow.phase, .noChanges)
        let completed = await flow.apply()
        XCTAssertFalse(completed)
    }
}
