import Foundation
import ServiceManagement
import VeiledCore

/// The daily agent the automation pane drives: query, activate, deactivate.
///
/// The pane drives the same controller the CLI's start and stop use: VeiledCore's
/// `AgentService`, which registers the bundled plist with SMAppService. The stub
/// stands in for UI tests, where a real registration would leave system state behind.
protocol DailyAgentControlling: Sendable {
    func isRegistered() async -> Bool
    func register() async throws
    func unregister() async throws
}

/// The shared agent service of the running bundle.
struct LiveDailyAgent: DailyAgentControlling {
    func isRegistered() async -> Bool {
        await Task.detached(priority: .utility) { AgentService().isRegistered }.value
    }

    func register() async throws {
        try await Task.detached(priority: .utility) { try AgentService().register() }.value
        UserDefaults.standard.set(false, forKey: AgentLaunchRefresh.pendingRefreshKey)
    }

    func unregister() async throws {
        try await Task.detached(priority: .utility) { try AgentService().unregister() }.value
        UserDefaults.standard.set(false, forKey: AgentLaunchRefresh.pendingRefreshKey)
    }
}

/// The in-memory agent the environment pins for UI tests: the toggle flips it
/// without touching the system's service management.
actor StubDailyAgent: DailyAgentControlling {
    private var registered: Bool

    init(registered: Bool) {
        self.registered = registered
    }

    func isRegistered() -> Bool {
        registered
    }

    func register() {
        registered = true
    }

    func unregister() {
        registered = false
    }
}

/// The launch-at-login option the automation pane drives: the app itself as a
/// login item, through SMAppService.mainApp. A fresh installation registers
/// nothing until the person turns it on.
protocol LoginItemControlling: Sendable {
    func isRegistered() async -> Bool
    func register() async throws
    func unregister() async throws
}

/// The app as a login item of the running bundle.
struct LiveLoginItem: LoginItemControlling {
    func isRegistered() async -> Bool {
        await Task.detached(priority: .utility) {
            switch SMAppService.mainApp.status {
            case .enabled, .requiresApproval: true
            default: false
            }
        }.value
    }

    func register() async throws {
        try await Task.detached(priority: .utility) { try SMAppService.mainApp.register() }.value
    }

    func unregister() async throws {
        try await Task.detached(priority: .utility) { try SMAppService.mainApp.unregister() }.value
    }
}

/// The in-memory login item the UI tests drive.
actor StubLoginItem: LoginItemControlling {
    private var registered: Bool

    init(registered: Bool = false) {
        self.registered = registered
    }

    func isRegistered() -> Bool {
        registered
    }

    func register() {
        registered = true
    }

    func unregister() {
        registered = false
    }
}
