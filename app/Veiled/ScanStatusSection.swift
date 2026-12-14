import SwiftUI

/// The scan state the popover and the dashboard share: the last scan, the next
/// scan when automation is active, and the preview offer while no scan has run.
struct ScanStatusSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Last scan")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                switch state.scanSummary {
                case .noScan:
                    Text("No scan has run")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("status.noScan")
                }
            }

            if case .noScan = state.scanSummary {
                Button("Preview Scan") {
                    openPreview()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .accessibilityIdentifier("status.previewScan")
            }

            if state.automation.isActive, let nextRun = state.automation.nextRun {
                HStack {
                    Text("Next scan")
                        .font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Text(RunTimeFormat.label(for: nextRun, relativeTo: Date()))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .accessibilityIdentifier("status.nextScan")
            }
        }
    }

    @Environment(\.openWindow) private var openWindow

    private func openPreview() {
        openWindow(id: "preview")
        NSApp.activate(ignoringOtherApps: true)
    }
}
