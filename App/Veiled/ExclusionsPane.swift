import AppKit
import SwiftUI
import VeiledCore

/// The exclusions pane: folders are added by selection dialog or by dragging
/// from Finder, found by search, removed one by one or all at once, and the
/// saved space carries its last measurement with an action to recalculate.
struct ExclusionsPane: View {
    @State private var model = ExclusionsModel()
    @State private var confirmingRemoveAll = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Spacer()
                Button("Remove All…") {
                    confirmingRemoveAll = true
                }
                .accessibilityIdentifier("exclusions.removeAll")
                Button("Add Folder…") {
                    presentDialog()
                }
                .buttonStyle(PrimaryButtonStyle())
                .controlSize(.small)
                .accessibilityIdentifier("exclusions.add")
            }

            TextField("Search by name or path", text: $model.query)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .accessibilityIdentifier("exclusions.search")

            measurement

            if model.failure != nil {
                StateCard(
                    tone: .failure,
                    eyebrow: "Exclusions",
                    title: "Could not update folder",
                    message: "The exclusion was not changed. Check access and try again.",
                    actionTitle: "Try Again",
                    actionIdentifier: "exclusions.retry"
                ) {
                    Task { await model.retryFailure() }
                }
                .accessibilityIdentifier("exclusions.failure")
            }

            if model.failure == nil || !model.entries.isEmpty {
                content
            }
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
            Text("Every managed folder returns to the backup.")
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

    private var measurement: some View {
        HStack(spacing: 8) {
            Text("Space saved")
                .font(.system(size: 13, weight: .semibold))
            if let savedBytes = model.savedBytes {
                Text(DiskSize.format(savedBytes))
                    .font(.system(size: 12, weight: .medium))
                    .accessibilityIdentifier("exclusions.saved")
            }
            Spacer()
            if let measuredAt = model.measuredAt {
                Text("Measured \(measuredAt.formatted(date: .numeric, time: .shortened))")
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
        }
    }

    /// The list, or the state that explains why there is none: no folder
    /// excluded yet, or no folder matching the search.
    @ViewBuilder
    private var content: some View {
        if model.entries.isEmpty {
            StateCard(
                tone: .empty,
                eyebrow: "Exclusions",
                title: "No folders excluded",
                message: "Folders found by a scan or added manually appear here.",
                actionTitle: "Add Folder",
                actionIdentifier: "exclusions.addFolder"
            ) {
                presentDialog()
            }
            .accessibilityIdentifier("exclusions.empty")
        } else if model.filtered.isEmpty {
            StateCard(
                tone: .empty,
                eyebrow: "Search",
                title: "No matching folders",
                message: "No exclusions match “\(model.query.trimmingCharacters(in: .whitespaces))”.",
                actionTitle: "Clear Search",
                actionIdentifier: "exclusions.clearSearch"
            ) {
                model.query = ""
            }
            .accessibilityIdentifier("exclusions.noMatch")
        } else {
            list
        }
    }

    private var list: some View {
        List {
            ForEach(model.filtered) { entry in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.name)
                            .font(.system(size: 12, weight: .medium))
                        Text(entry.path)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        Task { await model.remove(entry.path) }
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .help("Remove from exclusions")
                    .accessibilityIdentifier("exclusions.remove")
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(entry.path)
            }
        }
        .listStyle(.bordered)
    }

    private func presentDialog() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = "Choose a folder to keep out of backups"
        panel.directoryURL = URL(fileURLWithPath: Self.dialogDirectory)
        guard let window = NSApp.keyWindow ?? NSApp.windows.first(where: \.isVisible) else { return }
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            Task { await model.add(url.path) }
        }
    }

    /// The folder the panel opens at: the home folder, or the folder
    /// `VEILED_OPEN_PANEL_DIR` pins for UI tests, which cannot navigate the panel.
    private static var dialogDirectory: String {
        ProcessInfo.processInfo.environment["VEILED_OPEN_PANEL_DIR"] ?? NSHomeDirectory()
    }
}
