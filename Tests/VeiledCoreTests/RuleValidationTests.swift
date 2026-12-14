import Testing
@testable import VeiledCore

@Suite struct RuleValidationTests {
    @Test func emptyNameIsInvalid() {
        #expect(Rule(name: "").problem == .emptyName)
    }

    @Test func slashInNameIsInvalid() {
        #expect(Rule(name: "a/b").problem == .slashInName)
    }

    @Test func builtinNameIsInvalid() {
        #expect(Rule(name: "node_modules").problem == .builtinName)
    }

    @Test func namesOffTheBuiltInListAreValid() {
        for name in ["tmp", ".tmp", "gen", "Node_Modules"] {
            #expect(Rule(name: name, siblings: ["a.txt"]).problem == nil)
        }
    }

    @Test func aRuleWithoutSiblingsIsValid() {
        #expect(Rule(name: "tmp").problem == nil)
    }
}
