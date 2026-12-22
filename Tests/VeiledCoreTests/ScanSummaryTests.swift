import Foundation
import Testing
@testable import VeiledCore

private struct Fixture {
    let root: URL
    let directory: URL
    let store: CoreStore

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        directory = root.appendingPathComponent("data")
        try FileManager.default.createDirectory(at: directory.appendingPathComponent("core"), withIntermediateDirectories: true)
        store = CoreStore(directory: directory, home: root.path)
    }

    func put(_ name: String, _ text: String) throws {
        try text.write(to: directory.appendingPathComponent(name), atomically: true, encoding: .utf8)
    }

    func text(_ name: String) throws -> String {
        try String(contentsOf: directory.appendingPathComponent(name), encoding: .utf8)
    }
}

@Suite struct ScanSummaryTests {
    // With no state file, no scan has run.
    @Test func missingStateFileMeansNoScan() throws {
        let f = try Fixture()
        #expect(try f.store.loadScanSummary() == nil)
    }

    // An unreadable state file is an error, not a missing summary.
    @Test func unreadableStateFileThrows() throws {
        let f = try Fixture()
        try f.put("core/scan.json", "not json")
        #expect(throws: (any Error).self) { try f.store.loadScanSummary() }
    }

    @Test func savedSummaryRoundTrips() throws {
        let f = try Fixture()
        let date = Date(timeIntervalSince1970: 1_764_600_000)
        let summary = ScanSummary(date: date, applied: 12, returned: 3)
        try f.store.saveScanSummary(summary)
        #expect(try f.store.loadScanSummary() == summary)
    }

    @Test func summaryRoundTripsWithItsFolders() throws {
        let f = try Fixture()
        let summary = ScanSummary(
            date: Date(timeIntervalSince1970: 1_764_600_000), applied: 1, returned: 2,
            excludedFromBackup: [.init(path: "/p/build", bytes: 180)],
            includedInBackup: [.init(path: "/p/.venv", bytes: 1_400), .init(path: "/p/__pycache__", bytes: 0)])
        try f.store.saveScanSummary(summary)
        #expect(try f.store.loadScanSummary() == summary)
    }

    // A state file written before the folder lists existed loads with empty lists.
    @Test func stateFileWithoutFolderListsLoadsWithEmptyLists() throws {
        let f = try Fixture()
        try f.put("core/scan.json", #"{"finished_at": 1764600000, "applied": 4, "returned": 1}"#)
        let summary = try #require(try f.store.loadScanSummary())
        #expect(summary.applied == 4)
        #expect(summary.excludedFromBackup.isEmpty)
        #expect(summary.includedInBackup.isEmpty)
    }

    @Test func malformedFolderListThrows() throws {
        let f = try Fixture()
        try f.put("core/scan.json", #"{"finished_at": 1764600000, "applied": 1, "returned": 0, "excluded_from_backup": [{"path": "/p/build"}]}"#)
        #expect(throws: (any Error).self) { try f.store.loadScanSummary() }
    }

    @Test func failedScanSummaryRoundTripsWithItsError() throws {
        let f = try Fixture()
        let date = Date(timeIntervalSince1970: 1_764_600_000)
        let summary = ScanSummary(date: date, applied: 5, returned: 0, error: "two folders could not be excluded")
        try f.store.saveScanSummary(summary)
        #expect(try f.store.loadScanSummary() == summary)
    }

    @Test func failedScanSummaryRoundTripsWithItsFailures() throws {
        let f = try Fixture()
        let failures: [Reconfirmation.Failure] = [.init(path: "/p/a", reason: "denied"), .init(path: "/p/b", reason: "busy")]
        let summary = ScanSummary(
            date: Date(timeIntervalSince1970: 1_764_600_000), applied: 0, returned: 0,
            error: "/p/a: denied; /p/b: busy", failures: failures)
        try f.store.saveScanSummary(summary)
        #expect(try f.store.loadScanSummary() == summary)
    }

    // A state file written before the failure list existed gets it from its error text.
    @Test func stateFileWithoutFailureListReadsItFromTheError() throws {
        let f = try Fixture()
        try f.put("core/scan.json", #"{"finished_at": 1764600000, "applied": 0, "returned": 0, "error": "/p/a: not done. denied; /p/b c: busy"}"#)
        let summary = try #require(try f.store.loadScanSummary())
        #expect(summary.error == "/p/a: not done. denied; /p/b c: busy")
        #expect(summary.failures == [.init(path: "/p/a", reason: "not done. denied"), .init(path: "/p/b c", reason: "busy")])
    }

    @Test(arguments: ["the scan failed (exit code 3)", "/p/core/config.json: not valid", "/p/a: denied; /p/b"])
    func errorTextThatIsNotAFailureListHasNoFailures(error: String) throws {
        let f = try Fixture()
        try f.put("core/scan.json", #"{"finished_at": 1764600000, "applied": 0, "returned": 0, "error": "\#(error)"}"#)
        let summary = try #require(try f.store.loadScanSummary())
        #expect(summary.error == error)
        #expect(summary.failures.isEmpty)
    }

    // A scan that stopped records an empty list, so its error is never read as folders.
    @Test func stoppedScanKeepsItsErrorOutOfTheFailures() throws {
        let f = try Fixture()
        let summary = ScanSummary(
            date: Date(timeIntervalSince1970: 1_764_600_000), applied: 0, returned: 0, error: "/p/a: could not be read")
        try f.store.saveScanSummary(summary)
        #expect(try f.store.loadScanSummary() == summary)
    }

    @Test func malformedFailureListThrows() throws {
        let f = try Fixture()
        try f.put("core/scan.json", #"{"finished_at": 1764600000, "applied": 0, "returned": 0, "failures": [{"path": "/p/a"}]}"#)
        #expect(throws: (any Error).self) { try f.store.loadScanSummary() }
    }

    // Writing a new summary replaces the previous one.
    @Test func newSummaryReplacesThePreviousOne() throws {
        let f = try Fixture()
        try f.store.saveScanSummary(ScanSummary(date: Date(timeIntervalSince1970: 1_764_600_000), applied: 12, returned: 3, error: "old failure"))
        let newer = ScanSummary(date: Date(timeIntervalSince1970: 1_764_686_000), applied: 1, returned: 2)
        try f.store.saveScanSummary(newer)

        #expect(try f.store.loadScanSummary() == newer)
        #expect(try !f.text("core/scan.json").contains("old failure"))
    }

    @Test func failedWriteKeepsThePreviousSummary() throws {
        let f = try Fixture()
        try f.store.saveScanSummary(ScanSummary(date: Date(timeIntervalSince1970: 1_764_600_000), applied: 10, returned: 1))
        let folder = f.directory.appendingPathComponent("core").path
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder) }

        #expect(throws: (any Error).self) {
            try f.store.saveScanSummary(ScanSummary(date: Date(timeIntervalSince1970: 1_764_686_000), applied: 2, returned: 20))
        }

        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder)
        #expect(try f.store.loadScanSummary()?.applied == 10)
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: folder).filter { $0.hasSuffix(".tmp") }
        #expect(leftovers.isEmpty)
    }

    // A summary written while a reader loads always arrives whole.
    @Test func readersNeverSeeAPartialSummary() async throws {
        let f = try Fixture()
        let store = f.store
        let first = ScanSummary(date: Date(timeIntervalSince1970: 1_764_600_000), applied: 10, returned: 1)
        let second = ScanSummary(date: Date(timeIntervalSince1970: 1_764_686_000), applied: 2, returned: 20)
        let done = Flag()

        let writer = Task.detached(priority: .userInitiated) {
            for index in 0..<300 {
                try store.saveScanSummary(index.isMultiple(of: 2) ? first : second)
            }
            done.set()
        }
        var observed: [ScanSummary] = []
        while !done.isSet {
            if let summary = try store.loadScanSummary() { observed.append(summary) }
        }
        try await writer.value

        #expect(observed.allSatisfy { $0 == first || $0 == second })
    }
}

private final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    func set() { lock.lock(); value = true; lock.unlock() }
    var isSet: Bool { lock.lock(); defer { lock.unlock() }; return value }
}
