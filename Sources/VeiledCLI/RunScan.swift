import Foundation
import VeiledCore

enum RunScan {
    static func execute(dryRun: Bool, verbose: Bool) throws {
        checkDiskAccess()
        let store = CoreStore(directory: CoreStore.dataDirectory())
        let report: ((String) -> Void)? = verbose ? { note($0) } : nil
        if dryRun {
            try preview(store, report: report)
        } else {
            try apply(store, report: report)
        }
    }

    /// Reports the disk access the surface checks at run time, the way the app does
    /// in its warning: a missing access must not turn into a silently incomplete scan.
    /// The `VEILED_DISK_ACCESS` environment pins the result for tests (`granted` or
    /// `missing`), following the app's pin.
    private static func checkDiskAccess(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        switch environment["VEILED_DISK_ACCESS"] {
        case "granted":
            return
        case "missing":
            warnMissingAccess()
        default:
            if DiskAccess.check() == .missing {
                warnMissingAccess()
            }
        }
    }

    private static func warnMissingAccess() {
        warn("full disk access is missing; system folders may be missed - grant it in System Settings > Privacy & Security > Full Disk Access")
    }

    private static func apply(_ store: CoreStore, report: ((String) -> Void)?) throws {
        let applied = try ScanRunner.apply(store: store, warn: warn, report: report)
        saveSummary(applied, store: store)
        print(scanSummary(applied))
    }

    /// Replaces the summary in the state file, so the dashboard's last scan reflects the
    /// scheduled runs the agent performs too. A failed write keeps the scan's own output
    /// as the record of the run.
    private static func saveSummary(_ applied: ScanRunner.Applied, store: CoreStore) {
        let summary = ScanSummary(
            date: .now,
            applied: applied.excluded.count + applied.reapplied.count,
            returned: applied.returned.count,
            error: applied.failures.isEmpty ? nil : applied.failures.map(\.message).joined(separator: "; "))
        do {
            try store.saveScanSummary(summary)
        } catch {
            warn("could not save the scan summary: \(error.localizedDescription)")
        }
    }

    private static func scanSummary(_ applied: ScanRunner.Applied) -> String {
        var lines: [String] = []
        let returned = applied.returned.count
        let reapplied = applied.reapplied.count
        let saved = DiskSize.format(applied.savedBytes ?? 0)
        if returned > 0 {
            lines.append("Returned to backup: \(returned) exclusion\(returned == 1 ? "" : "s")")
        }
        if reapplied > 0 {
            lines.append("Re-applied: \(reapplied) lost exclusion\(reapplied == 1 ? "" : "s")")
        }
        if !applied.excluded.isEmpty {
            lines.append("Excluded: \(applied.excluded.count) new path\(applied.excluded.count == 1 ? "" : "s") (\(applied.totalExclusions) total, \(saved) saved)")
        } else {
            if reapplied == 0 { lines.append("Nothing new to exclude.") }
            lines.append("Managed: \(applied.totalExclusions) total, \(saved) saved")
        }
        return lines.joined(separator: "\n")
    }

    private static func warn(_ message: String) {
        FileHandle.standardError.write(Data("warning: \(message)\n".utf8))
    }

    private static func note(_ message: String) {
        FileHandle.standardError.write(Data("verbose: \(message)\n".utf8))
    }

    private static func preview(_ store: CoreStore, report: ((String) -> Void)?) throws {
        let preview = try ScanRunner.preview(store: store, report: report)
        if preview.isEmpty { print("Nothing would change.") }
        printGroup("Would exclude:", preview.newExclusions)
        printGroup("Would re-apply:", preview.reapplied)
        printGroup("Would return to backup:", preview.returned)
    }

    private static func printGroup(_ heading: String, _ paths: [String]) {
        guard !paths.isEmpty else { return }
        print(heading)
        for path in paths { print("  \(path)") }
    }
}
