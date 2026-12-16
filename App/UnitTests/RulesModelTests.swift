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

    func testSavingANewRuleAddsItToTheConfig() {
        let model = makeModel()
        model.load()
        model.beginCreation()
        model.draft.name = "tmp"
        model.saveDraft()

        XCTAssertEqual(model.rules, [Rule(name: "tmp")])
        XCTAssertFalse(model.isDraftShown, "a saved draft closes the sheet")
        XCTAssertEqual(makeModel().reloaded().rules, [Rule(name: "tmp")], "the rule is on disk")
    }

    func testEditingARuleReplacesIt() {
        let model = makeModel()
        model.load()
        model.beginCreation()
        model.draft.name = "gen"
        model.saveDraft()

        model.beginEdit(at: 0)
        XCTAssertEqual(model.draft.name, "gen")
        model.draft.name = "gen2"
        model.draft.siblings = "a.txt"
        model.saveDraft()

        XCTAssertEqual(model.rules, [Rule(name: "gen2", siblings: ["a.txt"])])
    }

    func testRemovingARuleTakesItOutOfTheConfig() {
        let model = makeModel()
        model.load()
        for name in ["one", "two"] {
            model.beginCreation()
            model.draft.name = name
            model.saveDraft()
        }

        model.removeRule(at: 0)

        XCTAssertEqual(model.rules.map(\.name), ["two"])
        XCTAssertFalse(model.removeFailed)
    }

    func testAnInvalidDraftIsNotSaved() {
        let model = makeModel()
        model.load()
        model.beginCreation()
        model.draft.name = "node_modules"
        model.saveDraft()

        XCTAssertTrue(model.rules.isEmpty)
        XCTAssertTrue(model.isDraftShown, "the sheet stays open on an invalid name")
    }

    func testAFailedSaveKeepsTheDraftAndTheRules() throws {
        let model = makeModel()
        model.load()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)

        model.beginCreation()
        model.draft.name = "tmp"
        model.saveDraft()

        XCTAssertTrue(model.saveFailed)
        XCTAssertTrue(model.isDraftShown, "the sheet stays open so Save Rule can try again")
        XCTAssertEqual(model.draft.name, "tmp")
        XCTAssertTrue(model.rules.isEmpty)
    }
}

private extension RulesModel {
    /// The model after loading the config from disk.
    func reloaded() -> RulesModel {
        load()
        return self
    }
}
