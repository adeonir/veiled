import Foundation
import Observation
import VeiledCore

/// One change the preview lists: what the scan would do to a folder and the space
/// the folder takes.
struct ScanChange: Identifiable, Equatable {
    enum Kind: CaseIterable {
        case exclude
        case reapply
        case returnToBackup

        /// The section row the table groups the kind under.
        var title: String {
            switch self {
            case .exclude: "Time Machine will stop backing up"
            case .reapply: "Time Machine will stop backing up again"
            case .returnToBackup: "Time Machine will back up again"
            }
        }
    }

    let kind: Kind
    let path: String
    let bytes: UInt64?

    var id: String { path }
    var folder: String { (path as NSString).lastPathComponent }
}

/// The preview and apply flow behind the Overview sheet: the computed changes, the
/// selection the person narrows, and what the apply did. The preview changes no
/// folder, and an empty one completes the scan. Applying runs the scan again, applies
/// the selected changes of the moment, and replaces the summary in the state file.
@MainActor
@Observable
final class ScanFlow {
    enum Phase: Equatable {
        case loading
        case preview
        case noChanges
        case applying(done: Int, total: Int)
        case partial(applied: Int, total: Int, failures: [Reconfirmation.Failure])
        case failed(String)
    }

    private(set) var phase: Phase = .loading
    private(set) var changes: [ScanChange] = []
    /// The paths the person unchecked; a change is selected until it is in here.
    private(set) var unchecked: Set<String> = []

    private let state: AppState

    init(state: AppState) {
        self.state = state
    }

    var selectedCount: Int { changes.count - changes.filter { unchecked.contains($0.path) }.count }

    func isSelected(_ change: ScanChange) -> Bool {
        !unchecked.contains(change.path)
    }

    func setSelected(_ change: ScanChange, _ selected: Bool) {
        if selected {
            unchecked.remove(change.path)
        } else {
            unchecked.insert(change.path)
        }
    }

    /// Computes the preview off the main thread. An empty preview completes the scan, so a
    /// failure from an earlier scan does not stay on the Overview.
    func load() async {
        phase = .loading
        await Self.pause()
        do {
            let preview = try await preview()
            changes = await Self.changes(of: preview)
            unchecked = []
            if preview.isEmpty {
                try await finishWithoutChanges()
            } else {
                phase = .preview
            }
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    /// Records the scan that found nothing to change, unless the person closed the sheet.
    private func finishWithoutChanges() async throws {
        guard !Task.isCancelled else { return }
        let store = state.store
        let applied = try await Task.detached(priority: .userInitiated) {
            try ScanRunner.finishWithoutChanges(store: store)
        }.value
        let summary = summary(for: applied)
        state.record(summary)
        phase = summary.error.map(Phase.failed) ?? .noChanges
    }

    /// Applies the selected changes of the moment; there is no second confirmation.
    /// The completed scan replaces the summary in the state file and the app state
    /// publishes it. Returns whether the flow completed with every change applied,
    /// so the sheet can close.
    func apply() async -> Bool {
        switch phase {
        case .preview, .partial: break
        default: return false
        }
        let total = selectedCount
        let skipping = unchecked
        phase = .applying(done: 0, total: total)
        await Self.pause()
        do {
            let applied = try await applyScan(skipping: skipping) { [weak self] done in
                Task { @MainActor in self?.progressed(done, of: total) }
            }
            let summary = summary(for: applied)
            state.record(summary)
            guard !applied.failures.isEmpty else { return true }
            let failedPaths = Set(applied.failures.map(\.path))
            changes = changes.filter { failedPaths.contains($0.path) }
            phase = .partial(
                applied: max(0, total - applied.failures.count), total: total, failures: applied.failures)
            return false
        } catch {
            let summary = ScanSummary(date: .now, applied: 0, returned: 0, error: error.localizedDescription)
            try? state.store.saveScanSummary(summary)
            state.record(summary)
            phase = .failed(error.localizedDescription)
            return false
        }
    }

    private func progressed(_ done: Int, of total: Int) {
        guard case .applying(let current, _) = phase, done > current else { return }
        phase = .applying(done: done, total: total)
    }

    /// A pause before each engine call, pinned by `VEILED_SCAN_DELAY` in
    /// milliseconds, so a UI test can observe the progress state; without it the
    /// flow runs as fast as the engine allows.
    private static func pause() async {
        guard let raw = ProcessInfo.processInfo.environment["VEILED_SCAN_DELAY"],
              let milliseconds = Int(raw), milliseconds > 0 else { return }
        try? await Task.sleep(for: .milliseconds(milliseconds))
    }

    // MARK: Engine calls off the main thread

    private func preview() async throws -> ScanRunner.Preview {
        let store = state.store
        return try await Task.detached(priority: .userInitiated) {
            try ScanRunner.preview(store: store)
        }.value
    }

    /// The preview's changes in the table's order, each with the size of its folder.
    private static func changes(of preview: ScanRunner.Preview) async -> [ScanChange] {
        await Task.detached(priority: .userInitiated) {
            let groups: [(ScanChange.Kind, [String])] = [
                (.exclude, preview.newExclusions),
                (.reapply, preview.reapplied),
                (.returnToBackup, preview.returned),
            ]
            return groups.flatMap { kind, paths in
                paths.map { ScanChange(kind: kind, path: $0, bytes: DiskSize.directorySize(at: $0)) }
            }
        }.value
    }

    private func applyScan(
        skipping: Set<String>, progress: @escaping @Sendable (Int) -> Void
    ) async throws -> ScanRunner.Applied {
        let store = state.store
        return try await Task.detached(priority: .userInitiated) {
            try ScanRunner.apply(store: store, skipping: skipping, progress: progress)
        }.value
    }

    /// The summary a completed scan replaces in the state file: the counts and the
    /// folders of the exclusions it applied and returned, and the error when there is one.
    private func summary(for applied: ScanRunner.Applied) -> ScanSummary {
        let summary = ScanSummary(date: .now, applied: applied)
        do {
            try state.store.saveScanSummary(summary)
            return summary
        } catch {
            return ScanSummary(
                date: summary.date,
                applied: summary.applied,
                returned: summary.returned,
                error: [summary.error, "could not save the scan summary: \(error.localizedDescription)"]
                    .compactMap { $0 }.joined(separator: "; "),
                failures: summary.failures,
                excludedFromBackup: summary.excludedFromBackup,
                includedInBackup: summary.includedInBackup)
        }
    }
}
