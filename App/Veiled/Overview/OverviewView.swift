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

            if !state.linkedTargets.isEmpty {
                LinkedTargetsNotice()
            }

            if let segments = state.impact.segments, !segments.isEmpty {
                spaceByFolder(segments)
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
            let date = RunTimeFormat.label(for: summary.date, relativeTo: Date())
            if summary.error == nil {
                Text("Last scan \(date)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            } else {
                // The date and the pill do not fit side by side in the card's width.
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("Last scan")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        ScanFailureBadge(summary: summary)
                    }
                    Text(date)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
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
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.border, lineWidth: 1))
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

/// The folders that can still be out of the backup because a link replaced the managed
/// folder, each with the action that includes it again.
private struct LinkedTargetsNotice: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Linked folders may still be out of the backup")
                .font(.system(size: 13, weight: .semibold))
            Text("Links replaced folders that Veiled managed. Veiled no longer manages the folders they point to.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(state.linkedTargets, id: \.self) { target in
                        HStack(spacing: 8) {
                            Text((target as NSString).abbreviatingWithTildeInPath)
                                .font(.system(size: 11))
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(target)
                                .accessibilityIdentifier("linkedTargets.path")
                            Spacer()
                            Button("Include in Backup") {
                                Task { await state.includeLinkedTarget(target) }
                            }
                            .controlSize(.small)
                            .accessibilityIdentifier("linkedTargets.include")
                        }
                    }
                }
            }
            .frame(maxHeight: 76)
            .fixedSize(horizontal: false, vertical: true)
            if let error = state.linkedTargetError {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .help(error)
                    .accessibilityIdentifier("linkedTargets.error")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.groupFill, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.border, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("linkedTargets.notice")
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
