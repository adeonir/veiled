import SwiftUI
import VeiledCore

/// The preview and apply flow's window: what the scan would change with the
/// detailed diagnosis expandable per group, one confirmation, and the screen with
/// what was actually applied.
struct PreviewView: View {
    @State private var flow = ScanFlow(state: AppState.shared)

    var body: some View {
        content
            .padding(24)
            .frame(minWidth: 460, minHeight: 380)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("preview.frame")
            .task {
                await flow.load()
            }
    }

    @ViewBuilder
    private var content: some View {
        switch flow.phase {
        case .loading:
            VStack(alignment: .leading, spacing: 8) {
                Text("Scan Preview")
                    .font(.system(size: 22, weight: .bold))
                ProgressView()
                Spacer()
            }
        case .preview(let preview):
            previewScreen(preview)
        case .applying:
            VStack(alignment: .leading, spacing: 8) {
                Text("Scan Preview")
                    .font(.system(size: 22, weight: .bold))
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Scanning and applying…")
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .accessibilityIdentifier("preview.applying")
        case .applied(let applied, let summary):
            appliedScreen(applied, summary)
        case .failed(let message):
            VStack(alignment: .leading, spacing: 8) {
                Text("Scan Preview")
                    .font(.system(size: 22, weight: .bold))
                Text(message)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("preview.error")
                Spacer()
            }
        }
    }

    private func previewScreen(_ preview: ScanRunner.Preview) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Scan Preview")
                .font(.system(size: 22, weight: .bold))
            Text("Review the changes before applying them.")
                .foregroundStyle(.secondary)
            ChangeGroup(title: "New exclusions", paths: preview.newExclusions, identifier: "preview.group.new")
            ChangeGroup(title: "Re-applications", paths: preview.reapplied, identifier: "preview.group.reapplied")
            ChangeGroup(title: "Returns to backup", paths: preview.returned, identifier: "preview.group.returned")
            Spacer()
            HStack {
                Spacer()
                Button("Apply Changes") {
                    Task { await flow.confirm() }
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("preview.apply")
            }
        }
    }

    private func appliedScreen(_ applied: ScanRunner.Applied, _ summary: ScanSummary) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Scan Applied")
                .font(.system(size: 22, weight: .bold))
            Text("\(summary.applied) applied, \(summary.returned) returned")
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("applied.counts")
            if let error = summary.error {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("applied.error")
            }
            ChangeGroup(title: "New exclusions", paths: applied.excluded, identifier: "applied.group.new", initiallyExpanded: true)
            ChangeGroup(title: "Re-applications", paths: applied.reapplied, identifier: "applied.group.reapplied", initiallyExpanded: true)
            ChangeGroup(title: "Returns to backup", paths: applied.returned, identifier: "applied.group.returned", initiallyExpanded: true)
            if !applied.failures.isEmpty {
                ChangeGroup(title: "Failures", paths: applied.failures, identifier: "applied.group.failures", initiallyExpanded: true)
            }
            Spacer()
        }
    }
}

/// One change group of the flow: the header with the count, and the detailed
/// diagnosis that expands per group.
private struct ChangeGroup: View {
    let title: String
    let paths: [String]
    let identifier: String

    @State private var expanded: Bool

    init(title: String, paths: [String], identifier: String, initiallyExpanded: Bool = false) {
        self.title = title
        self.paths = paths
        self.identifier = identifier
        _expanded = State(initialValue: initiallyExpanded)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Button {
                    expanded.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: expanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text(title)
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(identifier)
                Spacer(minLength: 0)
                Text(paths.isEmpty ? "None" : "\(paths.count)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("\(identifier).count")
            }

            if expanded {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(paths, id: \.self) { path in
                        Text(path)
                            .font(.system(size: 11))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .accessibilityIdentifier("\(identifier).detail")
                    }
                }
                .padding(.leading, 16)
            }
        }
    }
}
