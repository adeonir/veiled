import Foundation
import Observation
import VeiledCore

/// The preview and apply flow: the computed preview, the single confirmation, and
/// what was applied. The preview computes without writing; confirming runs the
/// scan again, applies the result of the moment, and replaces the summary in the
/// state file.
@MainActor
@Observable
final class ScanFlow {
    enum Phase: Equatable {
        case loading
        case preview(ScanRunner.Preview)
        case applying
        case applied(applied: ScanRunner.Applied, summary: ScanSummary)
        case failed(String)
    }

    private(set) var phase: Phase = .loading

    private let state: AppState

    init(state: AppState) {
        self.state = state
    }

    /// Computes the preview off the main thread.
    func load() async {
        phase = .loading
        await Self.pause()
        do {
            let preview = try await Self.preview()
            phase = .preview(preview)
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    /// Applies the scan of the moment; there is no second confirmation. The
    /// completed scan replaces the summary in the state file and the app state
    /// publishes it.
    func confirm() async {
        guard case .preview = phase else { return }
        phase = .applying
        await Self.pause()
        do {
            let applied = try await Self.applyScan()
            let summary = Self.summary(for: applied)
            state.record(summary)
            phase = .applied(applied: applied, summary: summary)
        } catch {
            let summary = ScanSummary(date: .now, applied: 0, returned: 0, error: error.localizedDescription)
            try? Self.store().saveScanSummary(summary)
            state.record(summary)
            phase = .failed(error.localizedDescription)
        }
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

    private static func store() -> CoreStore {
        CoreStore(directory: CoreStore.dataDirectory())
    }

    private static func preview() async throws -> ScanRunner.Preview {
        let store = store()
        return try await Task.detached(priority: .userInitiated) {
            try ScanRunner.preview(store: store)
        }.value
    }

    private static func applyScan() async throws -> ScanRunner.Applied {
        let store = store()
        return try await Task.detached(priority: .userInitiated) {
            try ScanRunner.apply(store: store)
        }.value
    }

    /// The summary a completed scan replaces in the state file: the counts of the
    /// exclusions it applied and returned, and the error when there is one.
    private static func summary(for applied: ScanRunner.Applied) -> ScanSummary {
        let failures = applied.failures.isEmpty ? nil : applied.failures.joined(separator: "; ")
        let summary = ScanSummary(
            date: .now,
            applied: applied.excluded.count + applied.reapplied.count,
            returned: applied.returned.count,
            error: failures)
        do {
            try store().saveScanSummary(summary)
            return summary
        } catch {
            return ScanSummary(
                date: summary.date,
                applied: summary.applied,
                returned: summary.returned,
                error: [summary.error, "could not save the scan summary: \(error.localizedDescription)"]
                    .compactMap { $0 }.joined(separator: "; "))
        }
    }
}
