import Foundation
import Observation
import VeiledCore

/// The state the popover and the dashboard show: the scan summary, the automation
/// status, and the backup impact. It reads the package's data files without writing
/// anything; the state file holding the scan summary is wired in by its own task,
/// so `no scan` is the only reachable summary here.
@MainActor
@Observable
final class AppState {
    private(set) var scanSummary: ScanSummaryState = .noScan
    private(set) var automation = AutomationState(isActive: false, nextRun: nil)
    private(set) var impact = ImpactState()
    /// The failure of the last daily-scan toggle, shown by the automation pane.
    private(set) var agentError: String?

    /// The daily agent controller the automation pane drives.
    private let agent: any DailyAgentControlling

    /// One state for the app, the popover, and the dashboard.
    static let shared = AppState()

    private var loaded = false

    init(agent: (any DailyAgentControlling)? = nil) {
        self.agent = agent ?? Self.makeAgentController()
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

    /// Loads the state once, on the first popover or dashboard display.
    func loadIfNeeded() async {
        guard !loaded else { return }
        loaded = true

        let store = CoreStore(directory: CoreStore.dataDirectory())
        let registry = (try? store.previewRegistry()) ?? Registry()
        impact.folderCount = registry.paths.count
        impact.savedBytes = registry.savedBytes

        automation = await Self.automationStatus(agent: agent, now: Date())
        await measureImpact(registry.paths)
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
            agentError = error.localizedDescription
        }
        automation = await Self.automationStatus(agent: agent, now: Date())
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

/// The summary of the last completed scan. The state file is defined in the shared
/// package by its own task; until then no scan can have run.
enum ScanSummaryState: Equatable {
    case noScan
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
