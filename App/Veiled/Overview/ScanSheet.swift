import SwiftUI
import VeiledCore

/// The sheet the Overview opens for a manual scan: the scan in progress, the
/// changes in a table the person narrows with checkboxes, the apply with its
/// progress, and the partial result when some folders fail. A completed apply
/// closes it.
struct ScanSheet: View {
    let onClose: () -> Void

    @State private var flow = ScanFlow(state: AppState.shared)

    private static let folderWidth: CGFloat = 170
    private static let spaceWidth: CGFloat = 70

    var body: some View {
        content
            .padding(24)
            .frame(width: 640, height: 420)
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
            VStack(alignment: .leading, spacing: 12) {
                title("Scan Preview")
                Spacer()
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Scanning folders…")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("preview.scanning.headline")
                }
                .frame(maxWidth: .infinity)
                Spacer()
                HStack {
                    Spacer()
                    cancelButton
                }
            }
        case .preview, .applying:
            changesScreen
        case .noChanges:
            VStack(alignment: .leading, spacing: 12) {
                title("Scan Preview")
                Spacer()
                VStack(spacing: 4) {
                    Text("No Changes Needed")
                        .font(.system(size: 17, weight: .semibold))
                        .accessibilityIdentifier("preview.empty.headline")
                    Text("Every folder already matches your rules.")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("preview.empty.body")
                }
                .frame(maxWidth: .infinity)
                Spacer()
                HStack {
                    Spacer()
                    Button("Done", action: onClose)
                        .buttonStyle(PrimaryButtonStyle())
                        .accessibilityIdentifier("preview.done")
                }
            }
        case .partial(let applied, let total, let failures):
            partialScreen(applied: applied, total: total, failures: failures)
        case .failed(let message):
            VStack(alignment: .leading, spacing: 8) {
                title("Scan Preview")
                Text(message)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("preview.error")
                Spacer()
                HStack {
                    Spacer()
                    Button("Done", action: onClose)
                        .buttonStyle(PrimaryButtonStyle())
                        .accessibilityIdentifier("preview.done")
                }
            }
        }
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 22, weight: .bold))
    }

    private var cancelButton: some View {
        Button("Cancel", action: onClose)
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("preview.cancel")
    }

    // MARK: Changes

    private var applying: Bool {
        if case .applying = flow.phase { return true }
        return false
    }

    private var changesScreen: some View {
        VStack(alignment: .leading, spacing: 12) {
            title("Scan Preview")
            Text("The scan found \(Self.changeCount(flow.changes.count)). Uncheck a folder to leave it as it is.")
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("preview.caption")
            table
            footer
        }
    }

    private var table: some View {
        VStack(spacing: 0) {
            tableHeader(["Folder", "Path", "Space"])
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(ScanChange.Kind.allCases, id: \.self) { kind in
                        let rows = flow.changes.filter { $0.kind == kind }
                        if !rows.isEmpty {
                            Text(kind.title)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 12)
                                .padding(.top, 10)
                                .padding(.bottom, 4)
                                .accessibilityIdentifier("preview.section.\(Self.identifier(of: kind))")
                            ForEach(rows) { change in
                                row(change)
                            }
                        }
                    }
                }
            }
        }
        .background(Palette.groupFill, in: RoundedRectangle(cornerRadius: 8))
    }

    private func tableHeader(_ names: [String]) -> some View {
        HStack(spacing: 8) {
            Text(names[0]).frame(width: Self.folderWidth + 24, alignment: .leading)
            Text(names[1]).frame(maxWidth: .infinity, alignment: .leading)
            Text(names[2]).frame(width: Self.spaceWidth, alignment: .trailing)
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private func row(_ change: ScanChange) -> some View {
        HStack(spacing: 8) {
            Toggle(isOn: Binding(
                get: { flow.isSelected(change) },
                set: { flow.setSelected(change, $0) }
            )) {
                Text(change.folder)
                    .lineLimit(1)
            }
            .toggleStyle(.checkbox)
            .disabled(applying)
            .frame(width: Self.folderWidth + 24, alignment: .leading)
            .accessibilityIdentifier("preview.check.\(change.folder)")
            Text(change.path)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("preview.row.path")
            Text(change.bytes.map(DiskSize.format) ?? "—")
                .font(.system(size: 11))
                .monospacedDigit()
                .frame(width: Self.spaceWidth, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 3)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if case .applying(let done, let total) = flow.phase {
                ProgressView(value: Double(done), total: Double(max(total, 1)))
                    .frame(width: 120)
                Text("Applying \(done) of \(total)…")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("preview.applying.headline")
            } else {
                Text("\(flow.selectedCount) of \(Self.changeCount(flow.changes.count)) selected")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("preview.count")
            }
            Spacer()
            cancelButton
                .disabled(applying)
            Button("Apply Changes") {
                Task { await applyAndClose() }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(applying)
            .accessibilityIdentifier("preview.apply")
        }
    }

    private func applyAndClose() async {
        if await flow.apply() { onClose() }
    }

    // MARK: Partial result

    private func partialScreen(applied: Int, total: Int, failures: [Reconfirmation.Failure]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            title("Some Changes Could Not Be Applied")
                .accessibilityIdentifier("partial.headline")
            Text("\(applied) of \(total) changes were applied. Veiled could not change \(failures.count == 1 ? "the folder" : "the folders") below. Check that it has Full Disk Access and try again.")
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("partial.body")
            VStack(spacing: 0) {
                tableHeader(["Folder", "Path", "Reason"])
                Divider()
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(failures, id: \.path) { failure in
                            HStack(spacing: 8) {
                                Text((failure.path as NSString).lastPathComponent)
                                    .lineLimit(1)
                                    .frame(width: Self.folderWidth + 24, alignment: .leading)
                                Text(failure.path)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Text(failure.reason)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.red)
                                    .lineLimit(2)
                                    .frame(width: 200, alignment: .trailing)
                                    .accessibilityIdentifier("partial.failure")
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 3)
                        }
                    }
                }
            }
            .background(Palette.groupFill, in: RoundedRectangle(cornerRadius: 8))
            HStack {
                Spacer()
                Button("Done", action: onClose)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("preview.done")
                Button("Try Again") {
                    Task { await applyAndClose() }
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("partial.tryAgain")
            }
        }
    }

    // MARK: Text

    private static func changeCount(_ count: Int) -> String {
        "\(count) \(count == 1 ? "change" : "changes")"
    }

    private static func identifier(of kind: ScanChange.Kind) -> String {
        switch kind {
        case .exclude: "exclude"
        case .reapply: "reapply"
        case .returnToBackup: "return"
        }
    }
}
