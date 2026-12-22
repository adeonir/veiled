import Foundation
import Observation
import VeiledCore

/// One rule being created or edited in the rules pane: the raw field text with
/// the core's validation applied inline at the name field.
struct RuleDraft: Equatable {
    var name = ""
    var siblings = ""
    /// The list position the draft replaces, or nil while creating.
    var editingIndex: Int?

    /// The reason the name is invalid, straight from the core's rule validation.
    var nameProblem: RuleError? {
        Rule(name: name).problem
    }

    /// The reason in the words the field shows. An empty name shows the field's
    /// hint instead, so the form opens without an error.
    var nameProblemMessage: String? {
        switch nameProblem {
        case .emptyName: nil
        case .slashInName: "The name may not contain a slash"
        case .builtinName: "This name is already on the list"
        case nil: nil
        }
    }

    /// The siblings as typed, split on commas.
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

/// The rules pane's state: the config's custom rules and the draft edited at
/// the fields. Saving goes through the package's locked config update, off the
/// main thread because a scan holds that lock; an invalid rule cannot be saved,
/// and its reason stays at the name field.
@MainActor
@Observable
final class RulesModel {
    private(set) var rules: [Rule] = []
    private(set) var loadError: String?
    /// The last save failed: the draft is kept and the pane reports the failure.
    private(set) var saveFailed = false
    /// The last removal failed: the rule is kept and the pane reports the failure.
    private(set) var removeFailed = false
    private(set) var isDraftShown = false
    /// Whether a save or removal is in progress. The draft and the list hold
    /// until it ends, since both refer to rules by position.
    private(set) var saving = false
    var draft = RuleDraft()

    private let store: CoreStore

    init(store: CoreStore = CoreStore(directory: CoreStore.dataDirectory())) {
        self.store = store
    }

    /// Loads the config's rules.
    func load() async {
        let store = store
        do {
            rules = try await Task.detached(priority: .utility) { try store.loadConfig().rules }.value
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    /// Opens the form for a new rule.
    func beginCreation() {
        guard !saving else { return }
        draft = RuleDraft()
        saveFailed = false
        isDraftShown = true
    }

    /// Opens the form with the rule at `index` ready for editing.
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

    /// Removes the rule at `index`. A failed removal keeps the rule, and the
    /// pane reports the failure.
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

    /// Saves the draft when it is valid, replacing the rule it edits or adding
    /// a new one. An invalid rule cannot be saved. A failed save keeps the draft
    /// and the rules as they were, so Try Again repeats the same save.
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
