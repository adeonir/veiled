import SwiftUI

/// The updates pane: the installed version, the check button in its states, and
/// the option that toggles the `veiled` command link in PATH.
struct UpdatesSection: View {
    @State private var model = UpdatesModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Veiled \(model.installedVersion)")
                        .font(.system(size: 13, weight: .semibold))
                        .accessibilityIdentifier("updates.version")
                    if case .available(let version) = model.check {
                        (Text("Version \(version) available").bold().foregroundStyle(.primary)
                            + Text(" · The app restarts after installation."))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("updates.available")
                    }
                    if case .upToDate = model.check {
                        Text("You're up to date")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("updates.upToDate")
                    }
                    if model.checkFailed {
                        Text("Could not check for updates")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Palette.statusOff)
                            .accessibilityIdentifier("updates.checkFailure")
                        Text("Check your connection and try again.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                checkButton
            }
            .settingsCard()

            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Command-line tool")
                        .font(.system(size: 13, weight: .semibold))
                    if let error = model.pathLinkError {
                        Text(error)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Palette.statusOff)
                            .accessibilityIdentifier("updates.pathLinkError")
                        Text("Check folder permissions and try again.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    } else {
                        Text(
                            model.pathLinkActive
                                ? LocalizedStringKey("Use the **veiled** command in Terminal")
                                : LocalizedStringKey("The **veiled** command is not installed")
                        )
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { model.pathLinkActive },
                    set: { model.setPathLink($0) }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                .accessibilityLabel("Command-line tool")
                .accessibilityIdentifier("updates.pathLink")
            }
            .settingsCard()
        }
    }

    @ViewBuilder
    private var checkButton: some View {
        if model.checkFailed {
            Button("Try Again") {
                Task { await model.checkForUpdates() }
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("updates.retry")
        } else {
            stateButton
        }
    }

    @ViewBuilder
    private var stateButton: some View {
        switch model.check {
        case .initial, .upToDate:
            Button("Check for Updates") {
                Task { await model.checkForUpdates() }
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("updates.check")
        case .available:
            // Installation arrives with the distribution spec; until then the
            // button only shows the state the mockup defines.
            Button("Install Update") {}
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("updates.install")
        case .checking:
            Button("Checking…") {}
                .buttonStyle(PrimaryButtonStyle())
                .disabled(true)
                .accessibilityIdentifier("updates.check")
        }
    }
}
