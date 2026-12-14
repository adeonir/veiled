import SwiftUI

/// The preview window's skeleton; the preview and apply flow fills it.
struct PreviewView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Scan Preview")
                .font(.system(size: 22, weight: .bold))
            Text("Review the changes before applying them.")
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(24)
        .frame(minWidth: 460, minHeight: 380)
        .accessibilityIdentifier("preview.frame")
    }
}
