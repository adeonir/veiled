import SwiftUI
import VeiledCore

/// The rules pane: the custom rules in a table with `+`, `−`, and edit in its
/// footer. Rules are created and edited in a sheet with the core's validation
/// applied inline at the name field. Required items are optional; a rule
/// without them makes the name decide.
struct RulesPane: View {
    @Bindable var model: RulesModel
    @State private var selection: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let error = model.loadError {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.statusOff)
            }
            VStack(spacing: 0) {
                content
                Divider()
                footer
            }
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            if model.removeFailed {
                Text("Could not remove the rule. Try again.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.statusOff)
                    .accessibilityIdentifier("rules.removeFailure")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rules.pane")
        .sheet(isPresented: Binding(
            get: { model.isDraftShown },
            set: { if !$0 { model.discardDraft() } }
        )) {
            RuleSheet(model: model)
        }
        .onChange(of: model.rules) { _, rules in
            if let index = selection, !rules.indices.contains(index) {
                selection = nil
            }
        }
        .task {
            await model.load()
        }
    }

    /// The table, or the empty state when there is no custom rule yet.
    @ViewBuilder
    private var content: some View {
        if model.rules.isEmpty {
            VStack(spacing: 4) {
                Text("No custom rules")
                    .font(.system(size: 17, weight: .bold))
                Text("Create a rule to find folders by name.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("rules.empty")
        } else {
            Table(model.rules.enumerated().map(RuleRow.init), selection: $selection) {
                TableColumn("Folder name") { item in
                    Text(item.rule.name)
                        .font(.system(size: 13))
                        .lineLimit(1)
                        .accessibilityIdentifier("rules.name.\(item.id)")
                }
                .width(min: 120, ideal: 200, max: 280)
                TableColumn("Required items") { item in
                    Text(item.rule.siblings.isEmpty ? "None" : item.rule.siblings.joined(separator: ", "))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .accessibilityIdentifier("rules.siblings.\(item.id)")
                }
            }
            .tableStyle(.inset(alternatesRowBackgrounds: true))
            .contextMenu(forSelectionType: Int.self, menu: { _ in }, primaryAction: { indices in
                if let index = indices.first {
                    model.beginEdit(at: index)
                }
            })
            .accessibilityIdentifier("rules.table")
        }
    }

    /// The table footer: `+` opens a new rule, `−` removes the selected rule, and
    /// the pencil edits it.
    private var footer: some View {
        HStack(spacing: 8) {
            Button {
                model.beginCreation()
            } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(.borderless)
            .disabled(model.saving)
            .help("Add a rule")
            .accessibilityLabel("Add")
            .accessibilityIdentifier("rules.plus")
            Button {
                if let index = selection {
                    Task { await model.removeRule(at: index) }
                }
            } label: {
                Image(systemName: "minus")
            }
            .buttonStyle(.borderless)
            .disabled(selection == nil || model.saving)
            .help("Remove the selected rule")
            .accessibilityLabel("Remove")
            .accessibilityIdentifier("rules.minus")
            Button {
                if let index = selection {
                    model.beginEdit(at: index)
                }
            } label: {
                Image(systemName: "pencil")
            }
            .buttonStyle(.borderless)
            .disabled(selection == nil || model.saving)
            .help("Edit the selected rule")
            .accessibilityLabel("Edit")
            .accessibilityIdentifier("rules.edit")
            Spacer()
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
    }
}

/// One listed rule, identified by its position in the config's list.
private struct RuleRow: Identifiable {
    let id: Int
    let rule: Rule

    init(_ item: (offset: Int, element: Rule)) {
        id = item.offset
        rule = item.element
    }
}

/// The create-and-edit sheet. The name's reason shows at the field while the
/// name is invalid, the field's hint while it is empty, and Save Rule stays
/// disabled until the name is valid.
private struct RuleSheet: View {
    @Bindable var model: RulesModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(model.draft.editingIndex == nil ? "New Rule" : "Edit Rule")
                .font(.system(size: 17, weight: .bold))

            VStack(alignment: .leading, spacing: 6) {
                Text("Folder name")
                    .font(.system(size: 13, weight: .semibold))
                TextField("generated", text: $model.draft.name)
                    .textFieldStyle(.roundedBorder)
                    .disabled(model.saving)
                    .accessibilityIdentifier("rules.nameField")
                if let message = model.draft.nameProblemMessage {
                    Text(message)
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.statusOff)
                        .accessibilityIdentifier("rules.nameProblem")
                } else {
                    Text("Enter a folder name without its path.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("Required items")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Optional")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                TextField("package.json, yarn.lock", text: $model.draft.siblings)
                    .textFieldStyle(.roundedBorder)
                    .disabled(model.saving)
                    .accessibilityIdentifier("rules.siblingsField")
                Text("Separate names with commas. Leave this blank to exclude every folder with this name.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if model.saveFailed {
                Text("Could not save rule. Your changes were not saved. Try again.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.statusOff)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("rules.saveFailure")
            }

            HStack(spacing: 8) {
                if model.saving {
                    ProgressView().controlSize(.small)
                    Text("Saving. A running scan can delay this.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("rules.saving")
                }
                Spacer()
                Button("Cancel") {
                    model.discardDraft()
                }
                .keyboardShortcut(.cancelAction)
                .disabled(model.saving)
                .accessibilityIdentifier("rules.cancel")
                Button("Save Rule") {
                    Task { await model.saveDraft() }
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(!model.draft.isValid || model.saving)
                .accessibilityIdentifier("rules.save")
            }
        }
        .padding(24)
        .frame(width: 452)
        .interactiveDismissDisabled(model.saving)
    }
}
