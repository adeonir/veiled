import SwiftUI

/// The scan state the popover shows: the last scan and the next scan, `Off` while
/// automation is inactive.
struct ScanStatusSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Last scan")
                            .font(.system(size: 13, weight: .semibold))
                        if case .summary(let summary) = state.scanSummary, summary.error != nil {
                            Text("Failed")
                                .font(.system(size: 11))
                                .foregroundStyle(Palette.onErrorTint)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Palette.errorTint, in: Capsule())
                                .accessibilityIdentifier("status.lastScanError")
                        }
                    }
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

                if case .summary(let summary) = state.scanSummary, summary.error == nil {
                    Text(Self.resultText(applied: summary.applied, returned: summary.returned))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("status.lastScan")
                }
            }

            if state.automation.isActive, let nextRun = state.automation.nextRun {
                nextScanRow(RunTimeFormat.label(for: nextRun, relativeTo: Date()))
            } else if !state.automation.isActive {
                nextScanRow("Off")
            }
        }
    }

    private func nextScanRow(_ value: String) -> some View {
        HStack {
            Text("Next scan")
                .font(.system(size: 13, weight: .semibold))
            Spacer()
            Text(value)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .accessibilityIdentifier("status.nextScan")
    }

    /// The last scan's counts in the mockup wording.
    static func resultText(applied: Int, returned: Int) -> String {
        let folders = applied == 1 ? "1 folder" : "\(applied) folders"
        return "\(folders) excluded, \(returned) returned to backup"
    }
}
