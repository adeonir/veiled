import Foundation
import Observation
import VeiledCore

/// The state the popover and the dashboard show: the scan summary, the automation
/// status, the backup impact, and the app's own disk access. It reads the package's
/// data files without writing anything; the summary of a manual scan is written by
/// the scan flow.
@MainActor
@Observable
final class AppState {
    private(set) var scanSummary: ScanSummaryState = .noScan
    private(set) var automation = AutomationState(isActive: false, nextRun: nil)
    private(set) var impact = ImpactState()
    /// The app's own disk access, `nil` until the first check completes.
    private(set) var diskAccess: DiskAccessStatus?

    /// One state for the app, the popover, and the dashboard.
    static let shared = AppState()

    private var loaded = false

    /// Loads the state once, on the first popover or dashboard display, and
    /// re-checks the disk access on every display, so a granted access loses
    /// the warning on the next reload.
    func loadIfNeeded() async {
        await checkDiskAccess()
        guard !loaded else { return }
        loaded = true

        let store = CoreStore(directory: CoreStore.dataDirectory())
        let registry = (try? store.previewRegistry()) ?? Registry()
        impact.folderCount = registry.paths.count
        impact.savedBytes = registry.savedBytes

        scanSummary = Self.scanSummaryState(store: store)
        automation = await Self.automationStatus()
        await measureImpact(registry.paths)
    }

    /// The scan summary state: the summary from the state file, no scan when the
    /// file is missing, and an unreadable file when the summary cannot be read.
    static func scanSummaryState(store: CoreStore) -> ScanSummaryState {
        do {
            guard let summary = try store.loadScanSummary() else { return .noScan }
            return .summary(summary)
        } catch {
            return .unreadable
        }
    }

    /// Publishes the summary of a scan this process just completed; the state file
    /// already holds it.
    func record(_ summary: ScanSummary) {
        scanSummary = .summary(summary)
    }

    /// The app's own disk access, probed through the shared check. `VEILED_DISK_ACCESS`
    /// pins the status for UI tests; without it the shared check probes a
    /// system-protected path.
    static func diskAccessStatus(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) async -> DiskAccessStatus {
        switch environment["VEILED_DISK_ACCESS"] {
        case "granted":
            return .granted
        case "missing":
            return .missing
        default:
            break
        }
        return await Task.detached(priority: .utility) {
            DiskAccess.check()
        }.value
    }

    /// Re-checks the app's own disk access off the main thread.
    private func checkDiskAccess() async {
        diskAccess = await Self.diskAccessStatus()
    }

    /// The automation status: whether the daily agent is registered and when the
    /// next daily scan runs. `VEILED_AUTOMATION` pins the status for UI tests;
    /// without it the shared agent service is queried.
    static func automationStatus(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        now: Date = Date()
    ) async -> AutomationState {
        switch environment["VEILED_AUTOMATION"] {
        case "on":
            return AutomationState(isActive: true, nextRun: nextDailyRun(after: now))
        case "off":
            return AutomationState(isActive: false, nextRun: nil)
        default:
            break
        }
        let isActive = await Task.detached(priority: .utility) {
            AgentService().isRegistered
        }.value
        return AutomationState(isActive: isActive, nextRun: isActive ? nextDailyRun(after: now) : nil)
    }

    /// The next occurrence of the daily scan time, 03:00 local time.
    static func nextDailyRun(after date: Date, calendar: Calendar = .current) -> Date? {
        let components = DateComponents(hour: 3, minute: 0)
        return calendar.nextDate(after: date, matching: components, matchingPolicy: .nextTime)
    }

    /// Measures the saved space per excluded folder off the main thread and builds
    /// the three impact segments: the two largest folders, then the remaining ones
    /// grouped.
    private func measureImpact(_ paths: [String]) async {
        let measurements = await Task.detached(priority: .utility) {
            await withTaskGroup(of: FolderMeasurement.self) { group in
                for path in paths {
                    group.addTask {
                        FolderMeasurement(path: path, bytes: DiskSize.directorySize(at: path))
                    }
                }
                var measurements: [FolderMeasurement] = []
                for await measurement in group {
                    measurements.append(measurement)
                }
                return measurements
            }
        }.value
        impact.segments = Self.segments(from: measurements)
    }

    /// The impact segments: the two largest folders first, the remaining folders
    /// grouped in a third segment.
    static func segments(from measurements: [FolderMeasurement]) -> [ImpactSegment] {
        let sorted = measurements
            .filter { $0.bytes > 0 }
            .sorted { $0.bytes > $1.bytes }
        var segments: [ImpactSegment] = sorted.prefix(2).map { measurement in
            ImpactSegment(name: measurement.name, bytes: measurement.bytes)
        }
        let rest = sorted.dropFirst(2)
        if !rest.isEmpty {
            let bytes = rest.reduce(0) { $0.addingReportingOverflow($1.bytes).overflow ? UInt64.max : $0 + $1.bytes }
            segments.append(ImpactSegment(name: "\(rest.count) other folders", bytes: bytes))
        }
        return segments
    }
}

/// The summary of the last completed scan, read from the state file the shared
/// package defines. A missing file means no scan has run; an unreadable file is
/// reported as an error in the summary section.
enum ScanSummaryState: Equatable {
    case noScan
    case summary(ScanSummary)
    case unreadable
}

struct AutomationState: Equatable {
    var isActive: Bool
    var nextRun: Date?
}

struct FolderMeasurement: Sendable {
    let path: String
    let bytes: UInt64

    var name: String {
        (path as NSString).lastPathComponent
    }
}

struct ImpactSegment: Identifiable, Equatable {
    let name: String
    let bytes: UInt64

    var id: String { name }
}

struct ImpactState {
    var folderCount = 0
    var savedBytes: UInt64?
    var segments: [ImpactSegment]?
}
