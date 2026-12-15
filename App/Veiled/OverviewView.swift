import SwiftUI
import VeiledCore

/// The dashboard's first pane: the scan status, the managed exclusions with the
/// saved space per folder, the daemon state, the config validity, and the installed
/// version.
struct OverviewView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ScanStatusSection()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Managed exclusions")
                        .font(.system(size: 13, weight: .semibold))
                    if state.overview.exclusions.isEmpty {
                        Text("No exclusions are managed yet.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(state.overview.exclusions) { row in
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.name)
                                    .font(.system(size: 13, weight: .medium))
                                Text(row.path)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            Text(row.savedBytes.map(DiskSize.format) ?? "—")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    statusRow("Daemon", value: state.automation.isActive ? "Active" : "Inactive", identifier: "overview.daemon")
                    statusRow("Config", value: state.overview.configValid ? "Valid" : "Invalid", identifier: "overview.config", valid: state.overview.configValid)
                    statusRow("Version", value: state.overview.version ?? "—", identifier: "overview.version")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overview.section")
    }

    private func statusRow(_ label: String, value: String, identifier: String, valid: Bool = true) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13, weight: .semibold))
            Spacer()
            Text(value)
                .font(.system(size: 11))
                .foregroundStyle(valid ? Color.secondary : Color.red)
        }
        .accessibilityIdentifier(identifier)
    }
}
