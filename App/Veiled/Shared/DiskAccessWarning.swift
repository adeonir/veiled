import SwiftUI

/// The missing disk access warning the popover and the dashboard show together:
/// the error-tinted banner with the shortcut to the Full Disk Access pane in
/// System Settings.
struct DiskAccessWarning: View {
    /// The explanation under the title, worded for the surface that shows it.
    let explanation: String
    var popover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Full Disk Access required")
                .font(.system(size: popover ? 12 : 13, weight: .semibold))
            Text(explanation)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            Button {
                openSystemSettings()
            } label: {
                Text("Open System Settings")
                    .frame(maxWidth: popover ? .infinity : nil)
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.top, 4)
            .accessibilityIdentifier("diskAccess.openSystemSettings")
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .systemRed).opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color(nsColor: .systemRed), lineWidth: 1)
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
