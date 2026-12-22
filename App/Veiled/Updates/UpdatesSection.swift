import SwiftUI

/// The updates pane: the installed version with the result of the update check, the
/// button that checks or installs, and the option that toggles the `veiled` command link in PATH.
struct UpdatesSection: View {
    @State private var model = UpdatesModel.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Veiled \(model.installedVersion)")
                        .font(.system(size: 13, weight: .semibold))
                        .accessibilityIdentifier("updates.version")
                    statusLines
                }
                Spacer()
                // Sparkle's window confirms the installation of an available update.
                Button(Self.buttonTitle(for: model.updateStatus)) {
                    model.checkForUpdates()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(model.updateStatus == .checking)
                .accessibilityIdentifier("updates.check")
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
                .disabled(!model.pathLinkReady)
                .accessibilityLabel("Command-line tool")
                .accessibilityIdentifier("updates.pathLink")
            }
            .settingsCard()
        }
    }

    @ViewBuilder
    private var statusLines: some View {
        switch model.updateStatus {
        case .idle, .checking:
            if let date = model.lastUpdateCheck {
                caption(Text("Last checked \(RunTimeFormat.pastLabel(for: date, relativeTo: Date()))"))
            }
        case .upToDate:
            caption(Text("You’re up to date"))
        case .available(let version):
            let available = Text("Version \(version) available").bold().foregroundStyle(.primary)
            caption(Text("\(available) · The app restarts after installation."))
        case .failed:
            Text("Could not check for updates")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Palette.statusOff)
                .accessibilityIdentifier("updates.checkError")
            caption(Text("Check your connection and try again."))
        }
    }

    private func caption(_ text: Text) -> some View {
        text
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("updates.status")
    }

    static func buttonTitle(for status: UpdateStatus) -> String {
        switch status {
        case .idle, .upToDate: "Check for Updates"
        case .checking: "Checking…"
        case .available: "Install Update"
        case .failed: "Try Again"
        }
    }
}
