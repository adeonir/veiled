import AppKit
import SwiftUI
import VeiledCore

/// The dashboard's first pane: three indicator cards (saved space, the daily scan,
/// the configuration), the space by folder with its legend, and the folders the
/// last scan excluded from and included in the backup.
struct OverviewView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top, spacing: 20) {
                spaceSavedCard
                dailyScanCard
                configurationCard
            }
            .fixedSize(horizontal: false, vertical: true)

            if let segments = state.impact.segments, !segments.isEmpty {
                spaceByFolder(segments)
            }

            if case .summary(let summary) = state.scanSummary {
                LastScanCard(summary: summary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overview.section")
    }

    // MARK: Cards

    private var spaceSavedCard: some View {
        let count = state.impact.folderCount
        return card(identifier: "overview.outOfBackup", spacing: 4) {
            CardTitle(text: "Space saved")
            Text(state.impact.savedBytes.map(DiskSize.format) ?? "—")
                .font(.system(size: 26, weight: .bold))
                .monospacedDigit()
            Text(count == 1 ? "1 folder out of backup" : "\(count) folders out of backup")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("overview.outOfBackup.caption")
        }
    }

    private var dailyScanCard: some View {
        card(identifier: "overview.daemon", spacing: 8) {
            CardTitle(text: "Daily scan")
            if state.automation.isActive {
                StatusPill(text: "Active", fill: Palette.successTint, textColor: Palette.onSuccessTint)
            } else {
                StatusPill(text: "Inactive", fill: Palette.neutralTint, textColor: .secondary)
            }
            lastScanLines
            Text("Next scan \(nextScanText)")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("status.nextScan")
        }
    }

    @ViewBuilder
    private var lastScanLines: some View {
        switch state.scanSummary {
        case .noScan:
            Text("No scan has run")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("status.noScan")
        case .summary(let summary):
            Text("Last scan \(RunTimeFormat.label(for: summary.date, relativeTo: Date()))")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            if let error = summary.error {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .lineLimit(2)
                    .accessibilityIdentifier("status.lastScanError")
            }
        case .unreadable:
            Text("Could not read the last scan")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("status.scanError")
        }
    }

    private var nextScanText: String {
        if state.automation.isActive, let nextRun = state.automation.nextRun {
            return RunTimeFormat.label(for: nextRun, relativeTo: Date())
        }
        return "Off"
    }

    private var configurationCard: some View {
        card(identifier: "overview.config", spacing: 8) {
            CardTitle(text: "Configuration")
            if state.overview.configValid {
                StatusPill(text: "Valid", fill: Palette.successTint, textColor: Palette.onSuccessTint)
            } else {
                StatusPill(text: "Invalid", fill: Palette.errorTint, textColor: Palette.onErrorTint)
                if let error = state.overview.configError {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .accessibilityIdentifier("overview.config.error")
                }
                Button("Show in Finder") {
                    Self.revealConfig()
                }
                .controlSize(.small)
                .accessibilityIdentifier("overview.config.showInFinder")
            }
        }
    }

    private func card<Content: View>(
        identifier: String, spacing: CGFloat, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: spacing) {
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 134, maxHeight: .infinity, alignment: .topLeading)
        .background(Palette.groupFill, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    /// Reveals the config file in Finder, or the data folder while no config
    /// file exists yet.
    private static func revealConfig() {
        let directory = CoreStore.dataDirectory()
        let file = directory.appendingPathComponent("core/config.json")
        if FileManager.default.fileExists(atPath: file.path) {
            NSWorkspace.shared.activateFileViewerSelecting([file])
        } else {
            NSWorkspace.shared.open(directory)
        }
    }

    // MARK: Space by folder

    private func spaceByFolder(_ segments: [ImpactSegment]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle(text: "Space by folder")
            ImpactBar(segments: segments, identifier: "overview.progressBar")
            FlowLayout(spacing: 16, rowSpacing: 6) {
                ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(ImpactBar.color(at: index, for: segment))
                            .frame(width: 8, height: 8)
                        Text(segment.name)
                            .font(.system(size: 11))
                        Text(DiskSize.format(segment.bytes))
                            .font(.system(size: 11, weight: .semibold))
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("overview.legend")
        }
    }
}

/// The muted title of an Overview card or section.
private struct CardTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.secondary)
    }
}

/// The folders the last scan excluded from and included in the backup, one row
/// per folder name with the sizes of same-name folders added up. A long list
/// scrolls inside the height the pane leaves.
private struct LastScanCard: View {
    let summary: ScanSummary

    private struct Row: Identifiable {
        let name: String
        let bytes: UInt64
        var id: String { name }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle(text: "Last scan")
            ViewThatFits(in: .vertical) {
                changes
                ScrollView {
                    changes
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Palette.groupFill, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overview.lastScan")
    }

    @ViewBuilder
    private var changes: some View {
        let excluded = Self.rows(summary.excludedFromBackup)
        let included = Self.rows(summary.includedInBackup)
        if excluded.isEmpty && included.isEmpty {
            // A summary written before the folder lists existed still has its counts.
            Text(summary.applied + summary.returned == 0
                ? "No changes"
                : ScanStatusSection.resultText(applied: summary.applied, returned: summary.returned))
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("status.lastScan")
        } else {
            VStack(alignment: .leading, spacing: 12) {
                if !excluded.isEmpty {
                    group("Excluded from backup", rows: excluded, identifier: "lastScan.excluded")
                }
                if !included.isEmpty {
                    group("Included in backup", rows: included, identifier: "lastScan.included")
                }
            }
        }
    }

    private func group(_ title: String, rows: [Row], identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            ForEach(rows) { row in
                HStack(spacing: 8) {
                    Text(row.name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 8)
                    Text(DiskSize.format(row.bytes))
                        .monospacedDigit()
                }
                .font(.system(size: 13))
                .frame(height: 16)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    /// One row per folder name, the sizes of same-name folders added up, largest first.
    private static func rows(_ folders: [ScanSummary.Folder]) -> [Row] {
        Dictionary(grouping: folders) { ($0.path as NSString).lastPathComponent }
            .map { name, folders in
                Row(name: name, bytes: folders.reduce(UInt64(0)) {
                    $0.addingReportingOverflow($1.bytes).overflow ? .max : $0 + $1.bytes
                })
            }
            .sorted { $0.bytes == $1.bytes ? $0.name < $1.name : $0.bytes > $1.bytes }
    }
}

/// Places its subviews in rows, left to right, starting a new row when the next
/// one does not fit the width.
private struct FlowLayout: Layout {
    let spacing: CGFloat
    let rowSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let positions = arrange(subviews, width: bounds.width).positions
        for (subview, position) in zip(subviews, positions) {
            subview.place(at: CGPoint(x: bounds.minX + position.x, y: bounds.minY + position.y), proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (positions: [CGPoint], size: CGSize) {
        var positions: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + rowSpacing
                rowHeight = 0
            }
            positions.append(CGPoint(x: x, y: y))
            usedWidth = max(usedWidth, x + size.width)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return (positions, CGSize(width: usedWidth, height: y + rowHeight))
    }
}

/// A rounded status pill: the badge the design draws for Active, Inactive, Valid,
/// and Invalid.
private struct StatusPill: View {
    let text: String
    let fill: Color
    let textColor: Color

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(textColor)
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(fill, in: RoundedRectangle(cornerRadius: 5))
    }
}
