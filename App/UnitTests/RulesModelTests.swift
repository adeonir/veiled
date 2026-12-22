import os
import XCTest
import VeiledCore
@testable import VeiledApp

/// The rules pane's state on a config in a temporary data directory.
@MainActor
final class RulesModelTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "veiled-rules-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeModel() -> RulesModel {
        RulesModel(store: CoreStore(directory: directory, home: directory.path))
    }

    // MARK: Draft

    func testAnEmptyNameShowsNoMessageButCannotBeSaved() {
        let draft = RuleDraft(name: "")
        XCTAssertNil(draft.nameProblemMessage, "an empty name shows the field's hint instead")
        XCTAssertFalse(draft.isValid)
    }

    func testANameWithASlashIsRefused() {
        let draft = RuleDraft(name: "a/b")
        XCTAssertEqual(draft.nameProblemMessage, "The name may not contain a slash")
        XCTAssertFalse(draft.isValid)
    }

    func testABuiltinNameIsRefused() {
        let draft = RuleDraft(name: "node_modules")
        XCTAssertEqual(draft.nameProblemMessage, "This name is already on the list")
        XCTAssertFalse(draft.isValid)
    }

    func testRequiredItemsSplitOnCommasAndDropBlanks() {
        let draft = RuleDraft(name: "gen", siblings: " a.txt, ,b.json ,")
        XCTAssertEqual(draft.siblingList, ["a.txt", "b.json"])
        XCTAssertEqual(draft.rule, Rule(name: "gen", siblings: ["a.txt", "b.json"]))
    }

    // MARK: Model

    func testSavingANewRuleAddsItToTheConfig() async {
        let model = makeModel()
        await model.load()
        model.beginCreation()
        model.draft.name = "tmp"
        await model.saveDraft()

        XCTAssertEqual(model.rules, [Rule(name: "tmp")])
        XCTAssertFalse(model.isDraftShown, "a saved draft closes the sheet")
        let reloaded = await makeModel().reloaded()
        XCTAssertEqual(reloaded.rules, [Rule(name: "tmp")], "the rule is on disk")
    }

    func testEditingARuleReplacesIt() async {
        let model = makeModel()
        await model.load()
        model.beginCreation()
        model.draft.name = "gen"
        await model.saveDraft()

        model.beginEdit(at: 0)
        XCTAssertEqual(model.draft.name, "gen")
        model.draft.name = "gen2"
        model.draft.siblings = "a.txt"
        await model.saveDraft()

        XCTAssertEqual(model.rules, [Rule(name: "gen2", siblings: ["a.txt"])])
    }

    func testRemovingARuleTakesItOutOfTheConfig() async {
        let model = makeModel()
        await model.load()
        for name in ["one", "two"] {
            model.beginCreation()
            model.draft.name = name
            await model.saveDraft()
        }

        await model.removeRule(at: 0)

        XCTAssertEqual(model.rules.map(\.name), ["two"])
        XCTAssertFalse(model.removeFailed)
    }

    func testAnInvalidDraftIsNotSaved() async {
        let model = makeModel()
        await model.load()
        model.beginCreation()
        model.draft.name = "node_modules"
        await model.saveDraft()

        XCTAssertTrue(model.rules.isEmpty)
        XCTAssertTrue(model.isDraftShown, "the sheet stays open on an invalid name")
    }

    func testAFailedSaveKeepsTheDraftAndTheRules() async throws {
        let model = makeModel()
        await model.load()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)

        model.beginCreation()
        model.draft.name = "tmp"
        await model.saveDraft()

        XCTAssertTrue(model.saveFailed)
        XCTAssertTrue(model.isDraftShown, "the sheet stays open so Save Rule can try again")
        XCTAssertEqual(model.draft.name, "tmp")
        XCTAssertTrue(model.rules.isEmpty)
    }

    // MARK: While a scan holds the data lock

    func testSavingDuringAScanLeavesTheMainThreadFree() async throws {
        let model = makeModel()
        await model.load()
        model.beginCreation()
        model.draft.name = "tmp"

        let scan = try holdDataLock()
        let save = Task { await model.saveDraft() }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertFalse(scan.isReleased, "the main thread runs while the save waits")

        await save.value
        XCTAssertEqual(model.rules, [Rule(name: "tmp")], "the rule is stored once the scan finishes")
        XCTAssertFalse(model.isDraftShown)
    }

    func testRemovingDuringAScanLeavesTheMainThreadFree() async throws {
        let model = makeModel()
        await addRules(["one", "two"], to: model)

        let scan = try holdDataLock()
        let removal = Task { await model.removeRule(at: 0) }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertFalse(scan.isReleased, "the main thread runs while the removal waits")

        await removal.value
        XCTAssertEqual(model.rules.map(\.name), ["two"])
    }

    func testARepeatedRemovalWhileOneWaitsRemovesOneRule() async throws {
        let model = makeModel()
        await addRules(["one", "two"], to: model)

        _ = try holdDataLock()
        let first = Task { await model.removeRule(at: 0) }
        let second = Task { await model.removeRule(at: 0) }
        await first.value
        await second.value

        XCTAssertEqual(model.rules.map(\.name), ["two"])
    }

    func testTheDraftCannotBeDiscardedOrReplacedWhileItIsSaving() async throws {
        let model = makeModel()
        await addRules(["one"], to: model)
        model.beginCreation()
        model.draft.name = "two"

        _ = try holdDataLock()
        let save = Task { await model.saveDraft() }
        try await Task.sleep(for: .milliseconds(100))
        model.discardDraft()
        model.beginEdit(at: 0)
        model.beginCreation()

        XCTAssertTrue(model.isDraftShown)
        XCTAssertEqual(model.draft.name, "two")
        await save.value
        XCTAssertEqual(model.rules.map(\.name), ["one", "two"])
    }

    private func addRules(_ names: [String], to model: RulesModel) async {
        await model.load()
        for name in names {
            model.beginCreation()
            model.draft.name = name
            await model.saveDraft()
        }
    }

    /// Holds the store's data lock the way an applying scan does, and releases it
    /// from a background queue, so a blocked main thread fails instead of hanging.
    private func holdDataLock() throws -> HeldLock {
        let folder = directory.appending(path: "core")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let descriptor = open(folder.appending(path: ".lock").path, O_RDWR | O_CREAT, 0o600)
        XCTAssertGreaterThanOrEqual(descriptor, 0)
        XCTAssertEqual(flock(descriptor, LOCK_EX), 0)
        let lock = HeldLock()
        DispatchQueue.global().asyncAfter(deadline: .now() + 1) {
            lock.markReleased()
            close(descriptor)
        }
        return lock
    }
}

private final class HeldLock: Sendable {
    private let released = OSAllocatedUnfairLock(initialState: false)

    var isReleased: Bool { released.withLock { $0 } }

    func markReleased() {
        released.withLock { $0 = true }
    }
}

private extension RulesModel {
    /// The model after loading the config from disk.
    func reloaded() async -> RulesModel {
        await load()
        return self
    }
}
