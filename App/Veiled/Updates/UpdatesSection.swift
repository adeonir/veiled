import SwiftUI

/// The updates pane: the installed version, the check button, and the option
/// that toggles the `veiled` command link in PATH.
struct UpdatesSection: View {
    @State private var model = UpdatesModel.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Veiled \(model.installedVersion)")
                        .font(.system(size: 13, weight: .semibold))
                        .accessibilityIdentifier("updates.version")
                }
                Spacer()
                Button("Check for Updates") {
                    model.checkForUpdates()
                }
                .buttonStyle(PrimaryButtonStyle())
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
}
