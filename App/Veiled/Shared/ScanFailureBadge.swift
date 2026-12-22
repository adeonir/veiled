import SwiftUI
import VeiledCore

/// The "Failed" pill of the last scan, shown in the menu bar popover and in the
/// daily scan card. A click opens the folders that failed with their reasons.
struct ScanFailureBadge: View {
    let summary: ScanSummary
    @State private var showsDetail = false

    var body: some View {
        Button {
            showsDetail.toggle()
        } label: {
            Text("Failed")
                .font(.system(size: 11))
                .foregroundStyle(Palette.onErrorTint)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Palette.failureTint, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help("Show what failed")
        .accessibilityIdentifier("status.lastScanError")
        .popover(isPresented: $showsDetail, arrowEdge: .bottom) {
            ScanFailureDetail(summary: summary)
        }
    }
}

/// The folders the last scan could not change, grouped by reason. A summary
/// without a folder list shows its error text.
private struct ScanFailureDetail: View {
    let summary: ScanSummary

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(ScanFailureText.headline(for: summary))
                    .font(.system(size: 13, weight: .semibold))
                    .accessibilityIdentifier("scanFailure.headline")
                ForEach(ScanFailureText.groups(of: summary.failures), id: \.reason) { group in
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(group.paths, id: \.self) { path in
                            Text((path as NSString).abbreviatingWithTildeInPath)
                                .font(.system(size: 10, design: .monospaced))
                                .accessibilityIdentifier("scanFailure.path")
                        }
                        Text(group.reason)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("scanFailure.reason")
                    }
                }
                if let text = ScanFailureText.unlistedError(of: summary) {
                    Text(text)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("scanFailure.error")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
            .padding(16)
            .frame(width: 340, alignment: .leading)
        }
        .frame(maxHeight: 320)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The wording and the grouping of the failure detail.
enum ScanFailureText {
    struct Group: Equatable {
        let reason: String
        var paths: [String]
    }

    static func headline(for summary: ScanSummary) -> String {
        switch summary.failures.count {
        case 0: "The last scan failed"
        case 1: "1 folder could not be changed"
        default: "\(summary.failures.count) folders could not be changed"
        }
    }

    /// The failures by reason, in the order the scan reported them.
    static func groups(of failures: [Reconfirmation.Failure]) -> [Group] {
        var groups: [Group] = []
        for failure in failures {
            if let index = groups.firstIndex(where: { $0.reason == failure.reason }) {
                groups[index].paths.append(failure.path)
            } else {
                groups.append(Group(reason: failure.reason, paths: [failure.path]))
            }
        }
        return groups
    }

    /// The part of the error that the folder list does not cover, such as a scan
    /// that stopped or a summary that could not be saved.
    static func unlistedError(of summary: ScanSummary) -> String? {
        guard let error = summary.error else { return nil }
        guard let listed = ScanSummary.errorText(for: summary.failures), error.hasPrefix(listed) else { return error }
        let rest = error.dropFirst(listed.count).drop { $0 == ";" || $0 == " " }
        return rest.isEmpty ? nil : String(rest)
    }
}
