import SwiftUI

/// The missing disk access warning the popover and the dashboard show together:
/// the banner-warning card with the shortcut to the Full Disk Access pane in
/// System Settings.
struct DiskAccessWarning: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.system(size: 13))
                Text("Full Disk Access is off")
                    .font(.system(size: 13, weight: .bold))
            }
            Text("The scan misses folders without Full Disk Access. Grant it in System Settings.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            Button("Open System Settings") {
                openSystemSettings()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
            .accessibilityIdentifier("diskAccess.openSystemSettings")
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(.orange, lineWidth: 1)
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
