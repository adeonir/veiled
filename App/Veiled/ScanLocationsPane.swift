import SwiftUI

/// The scan locations pane: the search and ignored paths the scan uses, each in a
/// table of equal height with `+` and `−` in its footer. The config holds them, so
/// they load with the automation model.
struct ScanLocationsPane: View {
    private let model = AutomationModel.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            PathsTable(
                title: "Search paths",
                hint: "These folders and their subfolders are scanned.",
                paths: model.searchPaths,
                saving: model.pathsSaving,
                identifier: "scanLocations.searchPaths",
                dialogMessage: "Choose a folder to scan",
                onAdd: { path in Task { await model.addSearchPath(path) } },
                onRemove: { path in Task { await model.removeSearchPath(path) } }
            )
            PathsTable(
                title: "Ignored paths",
                hint: "These folders are skipped during scans.",
                paths: model.ignorePaths,
                saving: model.pathsSaving,
                identifier: "scanLocations.ignorePaths",
                dialogMessage: "Choose a folder to skip during scans",
                onAdd: { path in Task { await model.addIgnorePath(path) } },
                onRemove: { path in Task { await model.removeIgnorePath(path) } }
            )
            if let error = model.pathsError {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.statusOff)
                    .accessibilityIdentifier("scanLocations.error")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scanLocations.pane")
        .task {
            await model.loadIfNeeded()
        }
    }
}

/// One path in a table, shown with the home folder as `~`.
private struct PathRow: Identifiable {
    let path: String
    var id: String { path }
    var display: String { (path as NSString).abbreviatingWithTildeInPath }
}

/// One path list: the title with its hint, and the table with `+`, which picks a
/// folder, and `−`, which removes the selected path. Folders dropped from Finder
/// on the table are added too.
private struct PathsTable: View {
    let title: String
    let hint: String
    let paths: [String]
    let saving: Bool
    let identifier: String
    let dialogMessage: String
    let onAdd: (String) -> Void
    let onRemove: (String) -> Void

    @State private var selection: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(hint)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: 0) {
                Table(paths.map(PathRow.init), selection: $selection) {
                    TableColumn("Path") { row in
                        Text(row.display)
                            .font(.system(size: 11, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(row.path)
                            .accessibilityIdentifier("\(identifier).row.\(row.path)")
                    }
                }
                .tableStyle(.inset(alternatesRowBackgrounds: true))
                .accessibilityIdentifier("\(identifier).table")
                Divider()
                footer
            }
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .dropDestination(for: URL.self) { urls, _ in
                for url in urls where url.hasDirectoryPath || Self.isDirectory(url.path) {
                    onAdd(url.path)
                }
                return true
            }
        }
        .frame(maxHeight: .infinity)
        .onChange(of: paths) { _, current in
            if let selected = selection, !current.contains(selected) {
                selection = nil
            }
        }
    }

    private static func isDirectory(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button {
                FolderDialog.present(message: dialogMessage, onChoose: onAdd)
            } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(.borderless)
            .disabled(saving)
            .help("Add a folder")
            .accessibilityLabel("Add")
            .accessibilityIdentifier("\(identifier).plus")
            Button {
                if let selected = selection {
                    onRemove(selected)
                }
            } label: {
                Image(systemName: "minus")
            }
            .buttonStyle(.borderless)
            .disabled(selection == nil || saving)
            .help("Remove the selected folder")
            .accessibilityLabel("Remove")
            .accessibilityIdentifier("\(identifier).minus")
            Spacer()
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
    }
}
