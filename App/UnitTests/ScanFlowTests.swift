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

    private func recordFailure() throws {
        try home.store.saveScanSummary(ScanSummary(date: .distantPast + 1e11, applied: 0, returned: 0, error: "denied"))
    }

    func testAScanWithNothingToDoClearsAnEarlierFailure() async throws {
        try recordFailure()

        await flow.load()

        XCTAssertEqual(flow.phase, .noChanges)
        let saved = try XCTUnwrap(try home.store.loadScanSummary())
        XCTAssertNil(saved.error)
        XCTAssertEqual(state.scanSummary, .summary(try XCTUnwrap(state.justApplied)))
    }

    func testAFolderReplacedByALinkIsDroppedAndItsTargetCanBeIncluded() async throws {
        let link = home.scan.appending(path: "images").path
        let target = home.root.appending(path: "outside").path
        try FileManager.default.createDirectory(atPath: target, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: target)
        try TimeMachine.add(target)
        try home.store.updateRegistry { $0.paths = [link] }
        try recordFailure()

        await flow.load()
        await state.reload()

        XCTAssertEqual(flow.phase, .noChanges)
        XCTAssertTrue(try home.store.loadRegistry().paths.isEmpty)
        XCTAssertNil(try home.store.loadScanSummary()?.error)
        XCTAssertEqual(state.linkedTargets, [target])

        makeImmutable(target)
        await state.includeLinkedTarget(target)
        XCTAssertEqual(state.linkedTargets, [target])
        XCTAssertNotNil(state.linkedTargetError)

        XCTAssertEqual(chflags(target, 0), 0)
        await state.includeLinkedTarget(target)
        XCTAssertFalse(TimeMachine.isExcluded(target))
        XCTAssertTrue(state.linkedTargets.isEmpty)
        XCTAssertNil(state.linkedTargetError)
    }

    func testAClosedPreviewRecordsNothing() async throws {
        let flow = try XCTUnwrap(flow)
        let load = Task { await flow.load() }
        load.cancel()
        await load.value

        XCTAssertNil(try home.store.loadScanSummary())
    }
}
