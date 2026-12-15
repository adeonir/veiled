import SwiftUI

/// The updates pane: the installed version, the check button in its states, and
/// the option that toggles the `veiled` command link in PATH.
struct UpdatesSection: View {
    @State private var model = UpdatesModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Updates")
                .font(.system(size: 13, weight: .semibold))

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Veiled \(model.installedVersion)")
                        .font(.system(size: 11))
                        .accessibilityIdentifier("updates.version")
                    if case .available(let version) = model.check {
                        Text("Version \(version) available")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("updates.available")
                    }
                }
                Spacer()
                checkButton
            }

            if model.checkFailed {
                StateCard(
                    tone: .failure,
                    eyebrow: "Updates",
                    title: "Could not check for updates",
                    message: "Check your connection and try again.",
                    actionTitle: "Try Again",
                    actionIdentifier: "updates.retry"
                ) {
                    Task { await model.checkForUpdates() }
                }
                .accessibilityIdentifier("updates.checkFailure")
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Command-line tool")
                        .font(.system(size: 11))
                    Text(
                        model.pathLinkActive
                            ? "veiled is available in PATH, linked to the app"
                            : "the veiled command is not linked to the app"
                    )
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    if let error = model.pathLinkError {
                        Text(error)
                            .font(.system(size: 11))
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("updates.pathLinkError")
                    }
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { model.pathLinkActive },
                    set: { model.setPathLink($0) }
                ))
                .toggleStyle(.switch)
                .accessibilityLabel("Command-line tool")
                .accessibilityIdentifier("updates.pathLink")
            }
        }
    }

    @ViewBuilder
    private var checkButton: some View {
        switch model.check {
        case .initial, .available:
            Button("Check for Updates") {
                Task { await model.checkForUpdates() }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityIdentifier("updates.check")
        case .checking:
            Button("Checking…") {}
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(true)
                .accessibilityIdentifier("updates.check")
        case .upToDate:
            Button("Up to date") {}
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(true)
                .accessibilityIdentifier("updates.check")
        }
    }
}
