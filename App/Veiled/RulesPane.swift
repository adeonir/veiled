import SwiftUI
import VeiledCore

/// The rules pane: custom rules created and edited with the core's validation
/// applied inline at the name field. Siblings are optional; a rule without
/// siblings makes the name decide.
struct RulesPane: View {
    let model: RulesModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if model.saveFailed {
                    StateCard(
                        tone: .failure,
                        eyebrow: "Rules",
                        title: "Could not save rule",
                        message: "Your changes were not saved. Try again.",
                        actionTitle: "Try Again",
                        actionIdentifier: "rules.retry"
                    ) {
                        model.saveDraft()
                    }
                    .accessibilityIdentifier("rules.saveFailure")
                }

                if let error = model.loadError {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                } else if model.rules.isEmpty, !model.isDraftShown {
                    StateCard(
                        tone: .empty,
                        eyebrow: "Rules",
                        title: "No custom rules",
                        message: "Create a rule to find folders by name.",
                        actionTitle: "New Rule",
                        actionIdentifier: "rules.create"
                    ) {
                        model.beginCreation()
                    }
                    .accessibilityIdentifier("rules.empty")
                } else if !model.rules.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Custom rules")
                            .font(.system(size: 13, weight: .bold))
                        ForEach(model.rules.indices, id: \.self) { index in
                            RuleRow(rule: model.rules[index], index: index) {
                                model.beginEdit(at: index)
                            }
                        }
                    }
                    .settingsCard()
                }

                if model.isDraftShown {
                    RuleDraftForm(model: model)
                }

                ScanPathsSection()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rules.pane")
        .task {
            model.load()
        }
    }
}

/// One listed rule with its name, its siblings or the name-decides hint, and
/// the edit action.
private struct RuleRow: View {
    let rule: Rule
    let index: Int
    let onEdit: () -> Void

    var body: some View {
        HStack {
            Text(rule.name)
                .font(.system(size: 12))
                .accessibilityIdentifier("rules.name.\(index)")
            Spacer()
            Text(rule.siblings.isEmpty ? "the name decides" : "Next to \(rule.siblings.joined(separator: ", "))")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("rules.siblings.\(index)")
            Button("Edit", action: onEdit)
                .controlSize(.small)
                .accessibilityIdentifier("rules.edit.\(index)")
        }
    }
}

/// The create-and-edit form. The name's reason shows at the field while the
/// draft is invalid, and Save stays disabled until it is not.
private struct RuleDraftForm: View {
    @Bindable var model: RulesModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Folder name")
                    .font(.system(size: 12, weight: .semibold))
                TextField("e.g. tmp", text: $model.draft.name)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("rules.nameField")
            }
            if let message = model.draft.nameProblemMessage {
                Text(message)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("rules.nameProblem")
            }
            HStack {
                Text("Items in the same folder")
                    .font(.system(size: 12, weight: .semibold))
                TextField("e.g. Cargo.toml, package.json", text: $model.draft.siblings)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("rules.siblingsField")
            }
            Text("Use a file or folder name, without slashes.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            HStack {
                if model.draft.editingIndex != nil {
                    Button("Remove Rule") {
                        model.removeEditedRule()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("rules.remove")
                }
                Spacer()
                Button("Cancel") {
                    model.discardDraft()
                }
                .accessibilityIdentifier("rules.cancel")
                Button("Save Rule") {
                    model.saveDraft()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!model.draft.isValid)
                .accessibilityIdentifier("rules.save")
            }
        }
        .padding(12)
        .background(.quinary, in: RoundedRectangle(cornerRadius: 8))
    }
}
