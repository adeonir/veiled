import Foundation
import Observation
import VeiledCore

struct RuleDraft: Equatable {
    var name = ""
    var siblings = ""
    var editingIndex: Int?

    var nameProblem: RuleError? {
        Rule(name: name).problem
    }

    var nameProblemMessage: String? {
        switch nameProblem {
        case .emptyName: nil
        case .slashInName: "The name may not contain a slash"
        case .builtinName: "This name is already on the list"
        case nil: nil
        }
    }

    var siblingList: [String] {
        siblings.split(whereSeparator: { $0 == "," || $0 == "\n" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    var isValid: Bool { nameProblem == nil }

    var rule: Rule {
        Rule(name: name, siblings: siblingList)
    }
}

@MainActor
@Observable
final class RulesModel {
    private(set) var rules: [Rule] = []
    private(set) var loadError: String?
    private(set) var saveFailed = false
    private(set) var removeFailed = false
    private(set) var isDraftShown = false
    private(set) var saving = false
    var draft = RuleDraft()

    private let store: CoreStore

    init(store: CoreStore = CoreStore(directory: CoreStore.dataDirectory())) {
        self.store = store
    }

    func load() async {
        let store = store
        do {
            rules = try await Task.detached(priority: .utility) { try store.loadConfig().rules }.value
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    func beginCreation() {
        guard !saving else { return }
        draft = RuleDraft()
        saveFailed = false
        isDraftShown = true
    }

    func beginEdit(at index: Int) {
        guard !saving, rules.indices.contains(index) else { return }
        let rule = rules[index]
        draft = RuleDraft(name: rule.name, siblings: rule.siblings.joined(separator: ", "), editingIndex: index)
        saveFailed = false
        isDraftShown = true
    }

    func discardDraft() {
        guard !saving else { return }
        closeDraft()
    }

    private func closeDraft() {
        isDraftShown = false
        saveFailed = false
        draft = RuleDraft()
    }

    func removeRule(at index: Int) async {
        guard !saving, rules.indices.contains(index) else { return }
        saving = true
        defer { saving = false }
        let store = store
        do {
            try await Task.detached(priority: .utility) {
                try store.updateConfig { config in
                    if config.rules.indices.contains(index) {
                        config.rules.remove(at: index)
                    }
                }
            }.value
            removeFailed = false
            await load()
        } catch {
            removeFailed = true
        }
    }

    func saveDraft() async {
        guard !saving, isDraftShown, draft.isValid else { return }
        saving = true
        defer { saving = false }
        let store = store
        let rule = draft.rule
        let index = draft.editingIndex
        do {
            try await Task.detached(priority: .utility) {
                try store.updateConfig { config in
                    if let index, config.rules.indices.contains(index) {
                        config.rules[index] = rule
                    } else {
                        config.rules.append(rule)
                    }
                }
            }.value
            saveFailed = false
            await load()
            closeDraft()
        } catch {
            saveFailed = true
        }
    }
}
