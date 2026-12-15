import AppKit
import SwiftUI
import VeiledCore

/// The exclusions pane: folders are added by the header's Add Folder, the footer's
/// `+`, or by dragging from Finder, found by search, removed with `−` or all at
/// once, and the footer carries the count and the last measurement with an action
/// to recalculate. The model is owned by the dashboard, whose header adds folders.
struct ExclusionsPane: View {
    @Bindable var model: ExclusionsModel
    @State private var confirmingRemoveAll = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Search by name or path", text: $model.query)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .accessibilityIdentifier("exclusions.search")

            if model.failure != nil {
                StateCard(
                    eyebrow: "Exclusions",
                    headline: "Could not update \(model.failureFolder ?? "folder")",
                    detail: "The exclusion was not changed. Check that Veiled has Full Disk Access and try again.",
                    tone: .failure,
                    identifier: "exclusions.failure"
                ) {
                    HStack(spacing: 8) {
                        Button("Try Again") {
                            Task { await model.retryFailure() }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .controlSize(.small)
                        .accessibilityIdentifier("exclusions.retry")
                        Button("Cancel") {
                            model.dismissFailure()
                        }
                        .controlSize(.small)
                        .accessibilityIdentifier("exclusions.cancelFailure")
                    }
                }
            }

            if model.failure == nil || !model.entries.isEmpty {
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
            }

            dropArea
        }
        .task {
            await model.load()
        }
        .dropDestination(for: URL.self) { urls, _ in
            Task { await model.addDropped(urls.map(\.path)) }
            return true
        }
        .confirmationDialog("Remove all exclusions?", isPresented: $confirmingRemoveAll, titleVisibility: .visible) {
            Button("Remove All", role: .destructive) {
                Task { await model.removeAll() }
            }
            .accessibilityIdentifier("exclusions.confirmRemoveAll")
            Button("Cancel", role: .cancel) {}
                .accessibilityIdentifier("exclusions.cancelRemoveAll")
        } message: {
            let count = model.entries.count
            Text("The \(count) \(count == 1 ? "folder" : "folders") will be included in backups again.")
        }
        .alert("Veiled", isPresented: Binding(
            get: { model.alertText != nil },
            set: { if !$0 { model.dismissAlert() } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.alertText ?? "")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("exclusions.pane")
    }

    /// The footer: the `+` and `−` controls, the folder count, the last
    /// measurement with its recalculation, and Remove All.
    private var footer: some View {
        HStack(spacing: 8) {
            Button {
                FolderDialog.present { path in
                    Task { await model.add(path) }
                }
            } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(.borderless)
            .help("Add a folder")
            .accessibilityLabel("Add")
            .accessibilityIdentifier("exclusions.plus")
            Button {
                Task { await model.removeSelected() }
            } label: {
                Image(systemName: "minus")
            }
            .buttonStyle(.borderless)
            .disabled(model.selection == nil)
            .help("Remove the selected exclusion")
            .accessibilityLabel("Remove")
            .accessibilityIdentifier("exclusions.minus")
            Text(model.countLabel)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("exclusions.count")
            Spacer()
            if let measuredAt = model.measuredAt {
                Text("Measured \(measuredAt.formatted(date: .abbreviated, time: .omitted)) at \(measuredAt.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("exclusions.measured")
            } else {
                Text("Not measured")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("exclusions.unmeasured")
            }
            Button("Recalculate") {
                Task { await model.recalculate() }
            }
            .controlSize(.small)
            .disabled(model.entries.isEmpty)
            .accessibilityIdentifier("exclusions.recalculate")
            Button("Remove All") {
                confirmingRemoveAll = true
            }
            .controlSize(.small)
            .disabled(model.entries.isEmpty)
            .accessibilityIdentifier("exclusions.removeAll")
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
    }

    /// The drop target for folders dragged from Finder.
    private var dropArea: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down.doc")
            Text("Drag a folder from Finder here")
                .font(.system(size: 13))
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
        .frame(height: 72)
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color(nsColor: .separatorColor), style: StrokeStyle(lineWidth: 1, dash: [4]))
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("exclusions.drop")
    }

    /// The table, or the state that explains why there is none: no folder
    /// excluded yet, or no folder matching the search.
    @ViewBuilder
    private var content: some View {
        if model.entries.isEmpty {
            stateText(
                headline: "No folders excluded",
                detail: "Add a folder with + or drag one from Finder.",
                identifier: "exclusions.empty"
            )
        } else if model.filtered.isEmpty {
            stateText(
                headline: "No Results for \(model.query.trimmingCharacters(in: .whitespaces))",
                detail: "Check the spelling or try a new search.",
                identifier: "exclusions.noMatch"
            )
        } else {
            table
        }
    }

    private func stateText(headline: String, detail: String, identifier: String) -> some View {
        VStack(spacing: 4) {
            Text(headline)
                .font(.system(size: 17, weight: .bold))
            Text(detail)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    private var table: some View {
        Table(model.filtered, selection: $model.selection) {
            TableColumn("Folder") { entry in
                HStack(spacing: 6) {
                    Image(systemName: "folder")
                        .foregroundStyle(.secondary)
                    Text(entry.name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(entry.path)
            }
            TableColumn("Path") { entry in
                Text(entry.path)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            TableColumn("Space saved") { entry in
                Text(model.sizes[entry.path].map(DiskSize.format) ?? "")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityIdentifier("exclusions.size")
            }
            .width(min: 90, ideal: 104, max: 140)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
    }
}

/// The folder selection dialog shared by the content header's Add Folder and the
/// footer's `+`.
@MainActor
enum FolderDialog {
    static func present(onChoose: @escaping (String) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = "Choose a folder to keep out of backups"
        panel.directoryURL = URL(fileURLWithPath: dialogDirectory)
        guard let window = NSApp.keyWindow ?? NSApp.windows.first(where: \.isVisible) else { return }
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            onChoose(url.path)
        }
    }

    /// The folder the panel opens at: the home folder, or the folder
    /// `VEILED_OPEN_PANEL_DIR` pins for UI tests, which cannot navigate the panel.
    private static var dialogDirectory: String {
        ProcessInfo.processInfo.environment["VEILED_OPEN_PANEL_DIR"] ?? NSHomeDirectory()
    }
}
