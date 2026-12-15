import SwiftUI

/// The scan state the popover and the Overview share: the last scan and the next
/// scan when automation is active. The preview action sits in the Overview's
/// content header, so this section offers none.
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
                case .summary(let summary):
                    Text(RunTimeFormat.label(for: summary.date, relativeTo: Date()))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                case .unreadable:
                    Text("Could not read the last scan")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("status.scanError")
                }
            }

            if case .summary(let summary) = state.scanSummary {
                Text("\(summary.applied) applied, \(summary.returned) returned")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("status.lastScan")
                if let error = summary.error {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("status.lastScanError")
                }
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
}
