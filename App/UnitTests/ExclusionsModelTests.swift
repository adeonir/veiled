import Darwin
import XCTest
import VeiledCore
@testable import VeiledApp

/// The exclusions pane's changes, search, and measurement on a store in a temporary data directory.
@MainActor
final class ExclusionsModelTests: XCTestCase {
    private var root: URL!
    private var locked: [String] = []

    override func setUp() async throws {
        let temporary = FileManager.default.temporaryDirectory.path
        let resolved = try XCTUnwrap(realpath(temporary, nil))
        defer { free(resolved) }
        root = URL(fileURLWithPath: String(cString: resolved))
            .appending(path: "veiled-exclusions-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        for path in locked { _ = chflags(path, 0) }
        try? FileManager.default.removeItem(at: root)
    }

    private var store: CoreStore { CoreStore(directory: root.appending(path: "data"), home: root.path) }

    private func folder(_ name: String) throws -> String {
        let url = root.appending(path: name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.path
    }

    private func makeImmutable(_ path: String) throws {
        XCTAssertEqual(chflags(path, UInt32(UF_IMMUTABLE)), 0)
        locked.append(path)
    }

    func testAddingFoldersUnderAManagedParentTellsAboutEachOne() async throws {
        let model = ExclusionsModel(store: store)
        let parent = try folder("parent")
        let first = try folder("parent/first")
        let second = try folder("parent/second")
        await model.add(parent)
        XCTAssertNil(model.alertText)

        await model.addDropped([first, second])

        XCTAssertEqual(
            model.alertText,
            "\(first) is already covered by \(parent)\n\(second) is already covered by \(parent)")
        XCTAssertEqual(model.entries.map(\.path), [parent, first, second])
    }

    func testAFailedSaveWhileAddingLeavesTheFolderInTheBackup() async throws {
        let model = ExclusionsModel(store: store)
        await model.add(try folder("existing"))
        let added = try folder("artifact")
        try makeImmutable(root.appending(path: "data/core/registry.json").path)

        await model.add(added)

        XCTAssertEqual(model.failure, .add(added))
        XCTAssertFalse(TimeMachine.isExcluded(added))
        XCTAssertEqual(try store.loadConfig().extraExclusions.contains(added), false)
    }

    func testRemoveAllReportsEveryFolderThatStaysExcluded() async throws {
        let model = ExclusionsModel(store: store)
        let kept = [try folder("first"), try folder("second")]
        let removed = try folder("third")
        for path in kept + [removed] { await model.add(path) }
        for path in kept { try makeImmutable(path) }

        await model.removeAll()

        let lines = model.alertText?.split(separator: "\n") ?? []
        XCTAssertEqual(lines.count, 2)
        for (line, path) in zip(lines, kept) {
            XCTAssertTrue(line.hasPrefix("\(path): "), String(line))
        }
        XCTAssertEqual(model.entries.map(\.path), kept)
        XCTAssertFalse(TimeMachine.isExcluded(removed))
    }

    func testRemovingTheSelectedFolderReturnsItToTheBackup() async throws {
        let model = ExclusionsModel(store: store)
        let path = try folder("artifact")
        await model.add(path)
        model.selection = path

        await model.removeSelected()

        XCTAssertNil(model.selection)
        XCTAssertNil(model.failure)
        XCTAssertEqual(model.entries, [])
        XCTAssertFalse(TimeMachine.isExcluded(path))
    }

    func testAFailedRemoveIsReportedAndCanBeRetried() async throws {
        let model = ExclusionsModel(store: store)
        let path = try folder("artifact")
        await model.add(path)
        let registry = root.appending(path: "data/core/registry.json").path
        try makeImmutable(registry)

        await model.remove(path)

        XCTAssertEqual(model.failure, .remove(path))
        XCTAssertEqual(model.failureFolder, "artifact")
        XCTAssertTrue(TimeMachine.isExcluded(path))

        XCTAssertEqual(chflags(registry, 0), 0)
        await model.retryFailure()

        XCTAssertNil(model.failure)
        XCTAssertEqual(model.entries, [])
        XCTAssertFalse(TimeMachine.isExcluded(path))
    }

    func testSearchingFiltersByNameAndPath() async throws {
        let model = ExclusionsModel(store: store)
        let modules = try folder("web/node_modules")
        let target = try folder("tool/target")
        await model.add(modules)
        await model.add(target)
        XCTAssertEqual(model.countLabel, "2 folders excluded")

        model.query = "NODE"
        XCTAssertEqual(model.filtered.map(\.path), [modules])
        XCTAssertEqual(model.countLabel, "1 of 2 folders")

        model.query = "tool/"
        XCTAssertEqual(model.filtered.map(\.path), [target])
    }

    func testRecalculatingMeasuresTheManagedFolders() async throws {
        let model = ExclusionsModel(store: store)
        let path = try folder("artifact")
        await model.add(path)
        try Data(repeating: 1, count: 8192).write(to: URL(fileURLWithPath: path).appending(path: "output"))

        await model.recalculate()

        XCTAssertNil(model.alertText)
        XCTAssertGreaterThanOrEqual(model.savedBytes ?? 0, 8192)
        XCTAssertGreaterThanOrEqual(model.sizes[path] ?? 0, 8192)
        XCTAssertNotNil(model.measuredAt)
    }
}
