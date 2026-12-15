import SwiftUI

/// The automation pane: turning the daily scan on and off, the launch-at-login
/// option, and the search and ignored paths the scan uses.
struct AutomationPane: View {
    @Environment(AppState.self) private var state
    private let model = AutomationModel.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                dailyScanCard
                if !state.automation.isActive {
                    StateCard(
                        tone: .empty,
                        eyebrow: "Automation",
                        title: "Daily scan is off",
                        message: "Turn it on to scan automatically every day.",
                        actionTitle: "Turn On",
                        actionIdentifier: "automation.turnOn"
                    ) {
                        Task { await state.setAutomation(true) }
                    }
                    .accessibilityIdentifier("automation.dailyScanOff")
                }
                loginItemCard
                PathsCard(
                    title: "Search Paths",
                    hint: "Folders the scan looks in for development artifacts.",
                    paths: model.searchPaths,
                    saving: model.pathsSaving,
                    fieldIdentifier: "automation.searchPathField",
                    addIdentifier: "automation.addSearchPath",
                    removePrefix: "automation.removeSearchPath",
                    onAdd: { path in Task { await model.addSearchPath(path) } },
                    onRemove: { path in Task { await model.removeSearchPath(path) } }
                )
                PathsCard(
                    title: "Ignored Paths",
                    hint: "Folders the scan never touches, even inside a search path.",
                    paths: model.ignorePaths,
                    saving: model.pathsSaving,
                    fieldIdentifier: "automation.ignorePathField",
                    addIdentifier: "automation.addIgnorePath",
                    removePrefix: "automation.removeIgnorePath",
                    onAdd: { path in Task { await model.addIgnorePath(path) } },
                    onRemove: { path in Task { await model.removeIgnorePath(path) } }
                )
                if let error = state.agentError {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("automation.agentError")
                }
                if let error = model.loginItemError {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("automation.loginItemError")
                }
                if let error = model.pathsError {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("automation.pathsError")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("automation.pane")
        .task {
            await model.loadIfNeeded()
        }
    }

    private var dailyScanCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Daily Scan")
                    .font(.system(size: 13, weight: .semibold))
                Text("Excludes development artifacts from the backup every day at 3:00.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("Daily Scan", isOn: Binding(
                get: { state.automation.isActive },
                set: { active in Task { await state.setAutomation(active) } }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
            .accessibilityIdentifier("automation.dailyScan")
        }
        .automationCard()
    }

    private var loginItemCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Launch at Login")
                    .font(.system(size: 13, weight: .semibold))
                Text("Opens Veiled when you log in.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("Launch at Login", isOn: Binding(
                get: { model.loginItemActive },
                set: { active in Task { await model.setLoginItem(active) } }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
            .accessibilityIdentifier("automation.loginItem")
        }
        .automationCard()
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
                        Image(systemName: "minus.circle")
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
                Button("Add") {
                    onAdd(newPath)
                    newPath = ""
                }
                .disabled(newPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || saving)
                .accessibilityIdentifier(addIdentifier)
            }
        }
        .automationCard()
    }
}

private extension View {
    /// The settings card the design tokens define: content background, a hairline
    /// border, and rounded corners on the window background.
    func automationCard() -> some View {
        self
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
            )
    }
}
