import AppKit
import SwiftUI
import VeiledCore

/// The dashboard's first pane: three indicator cards (saved space, the daily scan,
/// the configuration), the segmented bar of the backup impact, and the table of
/// the managed exclusions with the saved space per folder.
struct OverviewView: View {
    /// Switches the dashboard to the Exclusions pane.
    let onManageExclusions: () -> Void

    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top, spacing: 12) {
                outOfBackupCard
                dailyScanCard
                configurationCard
            }
            .fixedSize(horizontal: false, vertical: true)

            if let segments = state.impact.segments, !segments.isEmpty {
                ImpactBar(segments: segments, identifier: "overview.progressBar")
            }

            excludedFolders
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overview.section")
    }

    // MARK: Cards

    private var outOfBackupCard: some View {
        let count = state.impact.folderCount
        return card(identifier: "overview.outOfBackup") {
            Text("Out of backup")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Text(state.impact.savedBytes.map(DiskSize.format) ?? "—")
                .font(.system(size: 26, weight: .bold))
                .monospacedDigit()
            Text(count == 1 ? "1 folder excluded" : "\(count) folders excluded")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("overview.outOfBackup.caption")
        }
    }

    private var dailyScanCard: some View {
        card(identifier: "overview.daemon") {
            Text("Daily scan")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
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
            Text(ScanStatusSection.resultText(applied: summary.applied, returned: summary.returned))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .accessibilityIdentifier("status.lastScan")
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
        card(identifier: "overview.config") {
            Text("Configuration")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            if state.overview.configValid {
                StatusPill(text: "Valid", fill: Palette.successTint, textColor: Palette.onSuccessTint)
            } else {
                StatusPill(text: "Invalid", fill: Palette.errorTint, textColor: Palette.onErrorTint)
            }
            Text("Veiled \(state.overview.version ?? "—")")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            if !state.overview.configValid {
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

    private func card<Content: View>(identifier: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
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

    // MARK: Excluded folders

    private var excludedFolders: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Excluded folders")
                    .font(.system(size: 17, weight: .bold))
                Spacer()
                Button("Manage exclusions", action: onManageExclusions)
                    .controlSize(.small)
                    .accessibilityIdentifier("overview.manageExclusions")
            }
            table
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var table: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("Folder").frame(width: 150, alignment: .leading)
                Text("Path").frame(maxWidth: .infinity, alignment: .leading)
                Text("Space saved").frame(width: 90, alignment: .trailing)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .frame(height: 22)
            Divider()
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(state.overview.exclusions.enumerated()), id: \.element.id) { index, row in
                        tableRow(row)
                            .background(index.isMultiple(of: 2) ? Color.clear : Palette.groupFill)
                    }
                }
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
        }
    }

    private func tableRow(_ row: ExclusionRow) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "folder")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Text(row.name)
                    .font(.system(size: 13))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(width: 150, alignment: .leading)
            Text(row.path)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(row.savedBytes.map(DiskSize.format) ?? "—")
                .font(.system(size: 13))
                .monospacedDigit()
                .frame(width: 90, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .frame(height: 24)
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
            .background(fill, in: Capsule())
    }
}
