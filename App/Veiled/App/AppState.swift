import Foundation
import Observation
import VeiledCore

@MainActor
@Observable
final class AppState {
    private(set) var scanSummary: ScanSummaryState = .noScan
    private(set) var justApplied: ScanSummary?
    private(set) var automation = AutomationState(isActive: false, nextRun: nil)
    private(set) var impact = ImpactState()
    private(set) var agentError: String?
    private(set) var linkedTargets: [String] = []
    private(set) var linkedTargetError: String?

    private let agent: any DailyAgentControlling
    let store: CoreStore
    private(set) var overview = OverviewState()
    private(set) var diskAccess: DiskAccessStatus?

    static let shared = AppState()

    private var loaded = false
    private var dashboardVisible = false
    private var popoverVisible = false
    private var watcher: DataChangeWatcher?
    private var measurements: [String: UInt64] = [:]

    init(
        agent: (any DailyAgentControlling)? = nil,
        store: CoreStore = CoreStore(directory: CoreStore.dataDirectory())
    ) {
        self.agent = agent ?? Self.makeAgentController()
        self.store = store
    }

    static func makeAgentController(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> any DailyAgentControlling {
        switch environment["VEILED_AUTOMATION"] {
        case "on": StubDailyAgent(registered: true)
        case "off": StubDailyAgent(registered: false)
        default: LiveDailyAgent()
        }
    }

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
        impact.segments = Self.segments(
            from: registry.paths.compactMap { path in
                measurements[path].map { FolderMeasurement(path: path, bytes: $0) }
            })
        automation = await Self.automationStatus(agent: agent, now: Date())
    }

    func setDashboardVisible(_ visible: Bool) {
        dashboardVisible = visible
        updateWatching()
    }

    func setPopoverVisible(_ visible: Bool) {
        popoverVisible = visible
        updateWatching()
    }

    static func installedVersion(bundle: Bundle = .main) -> String? {
        bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    static func scanSummaryState(store: CoreStore) -> ScanSummaryState {
        do {
            guard let summary = try store.loadScanSummary() else { return .noScan }
            return .summary(summary)
        } catch {
            return .unreadable
        }
    }

    func record(_ summary: ScanSummary) {
        scanSummary = .summary(summary)
        justApplied = summary.error == nil ? summary : nil
    }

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

    private func checkDiskAccess() async {
        diskAccess = await Task.detached(priority: .utility) {
            DiskAccess.check()
        }.value
    }

    static func automationStatus(
        agent: any DailyAgentControlling,
        now: Date = Date()
    ) async -> AutomationState {
        let isActive = await agent.isRegistered()
        return AutomationState(isActive: isActive, nextRun: isActive ? nextDailyRun(after: now) : nil)
    }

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

    static func nextDailyRun(after date: Date, calendar: Calendar = .current) -> Date? {
        let components = DateComponents(hour: 3, minute: 0)
        return calendar.nextDate(after: date, matching: components, matchingPolicy: .nextTime)
    }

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
    var isOther = false

    var id: String { name }
}

struct ImpactState {
    var folderCount = 0
    var savedBytes: UInt64?
    var segments: [ImpactSegment]?
}

struct OverviewState {
    var exclusions: [ExclusionRow] = []
    var configValid = true
    var configError: String?
    var version: String?
}

struct ExclusionRow: Identifiable, Equatable {
    let path: String
    var savedBytes: UInt64?

    var id: String { path }
    var name: String {
        (path as NSString).lastPathComponent
    }
}
