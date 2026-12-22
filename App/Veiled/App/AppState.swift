import Foundation
import Observation
import VeiledCore

/// The state the popover and the dashboard show: the scan summary, the automation
/// status, the backup impact, the Overview pane's data, and the app's own disk
/// access. It reads the package's data files without writing anything; the summary
/// of a manual scan is written by the scan flow.
@MainActor
@Observable
final class AppState {
    private(set) var scanSummary: ScanSummaryState = .noScan
    /// The summary of a manual scan this process applied without errors, which the
    /// Overview header reports as "Just now".
    private(set) var justApplied: ScanSummary?
    private(set) var automation = AutomationState(isActive: false, nextRun: nil)
    private(set) var impact = ImpactState()
    /// The failure of the last daily-scan toggle, shown by the automation pane.
    private(set) var agentError: String?
    /// The targets of links that replaced managed folders, which can still be out of the backup.
    private(set) var linkedTargets: [String] = []
    /// The failure of the last attempt to include a linked target, shown by the Overview.
    private(set) var linkedTargetError: String?

    /// The daily agent controller the automation pane drives.
    private let agent: any DailyAgentControlling
    /// The data files the state reads; the scan flow applies against the same store.
    let store: CoreStore
    private(set) var overview = OverviewState()
    /// The app's own disk access, `nil` until the first check completes.
    private(set) var diskAccess: DiskAccessStatus?

    /// One state for the app, the popover, and the dashboard.
    static let shared = AppState()

    private var loaded = false
    private var dashboardVisible = false
    private var popoverVisible = false
    private var watcher: DataChangeWatcher?
    /// The folder sizes measured on the first load, kept across reloads so a reload
    /// never recalculates them.
    private var measurements: [String: UInt64] = [:]

    init(
        agent: (any DailyAgentControlling)? = nil,
        store: CoreStore = CoreStore(directory: CoreStore.dataDirectory())
    ) {
        self.agent = agent ?? Self.makeAgentController()
        self.store = store
    }

    /// The agent controller the pane drives. `VEILED_AUTOMATION` pins an
    /// in-memory agent for UI tests; without it the shared agent service of the
    /// running bundle is the controller.
    static func makeAgentController(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> any DailyAgentControlling {
        switch environment["VEILED_AUTOMATION"] {
        case "on": StubDailyAgent(registered: true)
        case "off": StubDailyAgent(registered: false)
        default: LiveDailyAgent()
        }
    }

    /// Loads the state for a popover or dashboard display: the first display loads
    /// everything and measures the folders; the later ones reload the data without
    /// measuring again. The disk access is re-checked on every display, so a
    /// granted access loses the warning on the next reload.
    func load() async {
        await checkDiskAccess()
        let first = !loaded
        loaded = true
        if first {
            let cacheURL = store.directory.appendingPathComponent("folder-sizes.json")
            if let data = try? Data(contentsOf: cacheURL),
               let cached = try? JSONDecoder().decode([String: UInt64].self, from: data) {
                measurements = cached
            }
        }
        await reload()
        if first {
            await measureFolders()
        }
    }

    /// Re-reads the registry, the scan summary, the config validity, the daemon
    /// state, and the installed version, keeping the measured folder sizes.
    func reload() async {
        let registry = (try? store.previewRegistry()) ?? Registry()
        do {
            try store.validateConfig()
            overview.configValid = true
            overview.configError = nil
        } catch {
            overview.configValid = false
            overview.configError = error.localizedDescription
        }

        impact.folderCount = registry.paths.count
        impact.savedBytes = registry.savedBytes
        linkedTargets = registry.pendingLinkedTargets
        if linkedTargets.isEmpty { linkedTargetError = nil }

        scanSummary = Self.scanSummaryState(store: store)
        overview.version = Self.installedVersion()
        overview.exclusions = registry.paths.map { path in
            ExclusionRow(path: path, savedBytes: measurements[path])
        }
        // Rebuilds the segments from the cached measurements, so a reload that adds
        // exclusions does not leave the bar with the previous distribution.
        impact.segments = Self.segments(
            from: registry.paths.compactMap { path in
                measurements[path].map { FolderMeasurement(path: path, bytes: $0) }
            })
        automation = await Self.automationStatus(agent: agent, now: Date())
    }

    /// Marks the dashboard's visibility. While a surface shows the data, changes to
    /// the data files reload it.
    func setDashboardVisible(_ visible: Bool) {
        dashboardVisible = visible
        updateWatching()
    }

    /// Marks the popover's visibility; see `setDashboardVisible`.
    func setPopoverVisible(_ visible: Bool) {
        popoverVisible = visible
        updateWatching()
    }

    /// The version the running bundle reports.
    static func installedVersion(bundle: Bundle = .main) -> String? {
        bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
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
        justApplied = summary.error == nil ? summary : nil
    }

    /// Returns a linked target to the backup and reloads the list; a failure keeps it listed.
    func includeLinkedTarget(_ target: String) async {
        let store = store
        do {
            try await Task.detached(priority: .userInitiated) {
                try store.includeLinkedTarget(target)
            }.value
            linkedTargetError = nil
        } catch {
            linkedTargetError = error.localizedDescription
        }
        await reload()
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
    /// next daily scan runs.
    static func automationStatus(
        agent: any DailyAgentControlling,
        now: Date = Date()
    ) async -> AutomationState {
        let isActive = await agent.isRegistered()
        return AutomationState(isActive: isActive, nextRun: isActive ? nextDailyRun(after: now) : nil)
    }

    /// Activates or deactivates the daily agent, then refreshes the automation
    /// state from the agent service. A new activation is scheduled by the bundled
    /// plist for the next daily time; deactivation only unregisters it.
    func setAutomation(_ active: Bool) async {
        do {
            if active {
                try await agent.register()
            } else {
                try await agent.unregister()
            }
            agentError = nil
        } catch {
            agentError = active ? "Could not turn on the daily scan" : "Could not turn off the daily scan"
        }
        automation = await Self.automationStatus(agent: agent, now: Date())
    }

    /// The next occurrence of the daily scan time, 03:00 local time.
    static func nextDailyRun(after date: Date, calendar: Calendar = .current) -> Date? {
        let components = DateComponents(hour: 3, minute: 0)
        return calendar.nextDate(after: date, matching: components, matchingPolicy: .nextTime)
    }

    /// Watches the data files for changes while the popover or the dashboard is
    /// visible, and reloads the data on each one.
    private func updateWatching() {
        let visible = dashboardVisible || popoverVisible
        if visible, watcher == nil {
            let directory = store.directory
            watcher = DataChangeWatcher(paths: [directory, directory.appendingPathComponent("core")]) { [weak self] in
                Task { @MainActor in
                    await self?.reload()
                }
            }
            watcher?.start()
        } else if !visible, let watcher {
            watcher.stop()
            self.watcher = nil
        }
    }

    /// Measures the saved space per excluded folder off the main thread, fills the
    /// Overview rows, and builds the impact segments: the five largest folders,
    /// then the remaining ones grouped.
    private func measureFolders() async {
        let paths = overview.exclusions.map(\.path)
        let collected = await Task.detached(priority: .utility) {
            await withTaskGroup(of: FolderMeasurement.self) { group in
                for path in paths {
                    group.addTask {
                        FolderMeasurement(path: path, bytes: DiskSize.directorySize(at: path))
                    }
                }
                var collected: [FolderMeasurement] = []
                for await measurement in group {
                    collected.append(measurement)
                }
                return collected
            }
        }.value
        for measurement in collected {
            measurements[measurement.path] = measurement.bytes
        }
        overview.exclusions = overview.exclusions.map { row in
            var row = row
            row.savedBytes = measurements[row.path]
            return row
        }
        let currentPaths = Set(overview.exclusions.map(\.path))
        measurements = measurements.filter { currentPaths.contains($0.key) }
        impact.segments = Self.segments(from: overview.exclusions.compactMap { row in
            measurements[row.path].map { FolderMeasurement(path: row.path, bytes: $0) }
        })
        let cached = measurements
        let cacheURL = store.directory.appendingPathComponent("folder-sizes.json")
        await Task.detached(priority: .utility) {
            guard let data = try? JSONEncoder().encode(cached) else { return }
            try? FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: cacheURL, options: .atomic)
        }.value
    }

    /// The impact segments: the five largest folders first, the remaining folders
    /// grouped in a last segment. A folder inside another one adds no space.
    static func segments(from measurements: [FolderMeasurement]) -> [ImpactSegment] {
        let outermost = Set(DiskSize.outermost(measurements.map(\.path)))
        let counted = measurements.filter { outermost.contains($0.path) && $0.bytes > 0 }
        let grouped = Dictionary(grouping: counted, by: \.name)
        let groups: [(name: String, bytes: UInt64, count: Int)] = grouped.map { name, folders in
            let bytes = folders.reduce(UInt64(0)) {
                $0.addingReportingOverflow($1.bytes).overflow ? UInt64.max : $0 + $1.bytes
            }
            return (name: name, bytes: bytes, count: folders.count)
        }
        let sorted = groups.sorted { first, second in
            first.bytes == second.bytes ? first.name < second.name : first.bytes > second.bytes
        }
        var segments: [ImpactSegment] = sorted.prefix(5).map { group in
            ImpactSegment(name: group.name, bytes: group.bytes)
        }
        let rest = sorted.dropFirst(5)
        if !rest.isEmpty {
            let bytes = rest.reduce(0) { $0.addingReportingOverflow($1.bytes).overflow ? UInt64.max : $0 + $1.bytes }
            let count = rest.reduce(0) { $0 + $1.count }
            segments.append(ImpactSegment(name: "\(count) other folder\(count == 1 ? "" : "s")", bytes: bytes, isOther: true))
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
    /// The grouped remainder, drawn in the gray of the meter.
    var isOther = false

    var id: String { name }
}

struct ImpactState {
    var folderCount = 0
    var savedBytes: UInt64?
    var segments: [ImpactSegment]?
}

/// The Overview pane's data: the managed exclusions with the measured saved space
/// per folder, the config validity with the reason it is invalid, and the
/// installed version.
struct OverviewState {
    var exclusions: [ExclusionRow] = []
    var configValid = true
    /// The validation problem, so the invalid state can name it.
    var configError: String?
    var version: String?
}

/// One managed exclusion row: the folder and its measured saved space, `nil` while
/// it has not been measured.
struct ExclusionRow: Identifiable, Equatable {
    let path: String
    var savedBytes: UInt64?

    var id: String { path }
    var name: String {
        (path as NSString).lastPathComponent
    }
}
