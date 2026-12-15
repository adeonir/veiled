import SwiftUI

/// The missing disk access warning the popover and the dashboard show together:
/// the error-tinted banner with the shortcut to the Full Disk Access pane in
/// System Settings.
struct DiskAccessWarning: View {
    /// The explanation under the title, worded for the surface that shows it.
    let explanation: String
    var popover = false

    var body: some View {
        VStack(alignment: .leading, spacing: popover ? 4 : 8) {
            HStack(spacing: 6) {
                if !popover {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color(nsColor: .systemRed))
                        .font(.system(size: 13))
                }
                Text("Full Disk Access required")
                    .font(.system(size: popover ? 12 : 13, weight: popover ? .semibold : .bold))
            }
            Text(explanation)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            if popover {
                Button {
                    openSystemSettings()
                } label: {
                    Text("Open System Settings")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 4)
                .accessibilityIdentifier("diskAccess.openSystemSettings")
            } else {
                Button("Open System Settings") {
                    openSystemSettings()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .accessibilityIdentifier("diskAccess.openSystemSettings")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .systemRed).opacity(popover ? 0.12 : 0.08), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color(nsColor: .systemRed).opacity(popover ? 1 : 0.5), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("diskAccess.warning")
    }

    /// Opens System Settings at the Full Disk Access pane.
    private func openSystemSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFilesAccess") {
            NSWorkspace.shared.open(url)
        }
    }
}
