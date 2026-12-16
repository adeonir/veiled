import SwiftUI

/// The search and ignored paths the scan uses, edited in place. The config holds
/// them, so they load with the automation model.
struct ScanPathsSection: View {
    private let model = AutomationModel.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            PathsCard(
                title: "Search paths",
                hint: "Folders the scan looks in for development artifacts.",
                paths: model.searchPaths,
                saving: model.pathsSaving,
                fieldIdentifier: "rules.searchPathField",
                addIdentifier: "rules.addSearchPath",
                removePrefix: "rules.removeSearchPath",
                onAdd: { path in Task { await model.addSearchPath(path) } },
                onRemove: { path in Task { await model.removeSearchPath(path) } }
            )
            PathsCard(
                title: "Ignored paths",
                hint: "Folders the scan never touches, even inside a search path.",
                paths: model.ignorePaths,
                saving: model.pathsSaving,
                fieldIdentifier: "rules.ignorePathField",
                addIdentifier: "rules.addIgnorePath",
                removePrefix: "rules.removeIgnorePath",
                onAdd: { path in Task { await model.addIgnorePath(path) } },
                onRemove: { path in Task { await model.removeIgnorePath(path) } }
            )
            if let error = model.pathsError {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("rules.pathsError")
            }
        }
        .task {
            await model.loadIfNeeded()
        }
    }
}

/// One path list card: the rows with their remove buttons and the add field. The
/// rows show the paths the saved config holds after the last edit.
private struct PathsCard: View {
    let title: String
    let hint: String
    let paths: [String]
    let saving: Bool
    let fieldIdentifier: String
    let addIdentifier: String
    let removePrefix: String
    let onAdd: (String) -> Void
    let onRemove: (String) -> Void

    @State private var newPath = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
            Text(hint)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            if paths.isEmpty {
                Text("No paths")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            ForEach(paths, id: \.self) { path in
                HStack(spacing: 8) {
                    Text(path)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(path)
                    Spacer()
                    Button {
                        onRemove(path)
                    } label: {
                        Text("−")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .disabled(saving)
                    .accessibilityIdentifier("\(removePrefix).\(path)")
                    .accessibilityLabel("Remove \(path)")
                }
                if path != paths.last {
                    Divider()
                }
            }
            HStack(spacing: 8) {
                TextField("Add folder path", text: $newPath)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11))
                    .accessibilityIdentifier(fieldIdentifier)
                Button("+") {
                    onAdd(newPath)
                    newPath = ""
                }
                .disabled(newPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || saving)
                .accessibilityLabel("Add path")
                .accessibilityIdentifier(addIdentifier)
            }
        }
        .settingsCard()
    }
}
