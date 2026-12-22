import Foundation
import ServiceManagement
import VeiledCore

protocol DailyAgentControlling: Sendable {
    func isRegistered() async -> Bool
    func register() async throws
    func unregister() async throws
}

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

protocol LoginItemControlling: Sendable {
    func isRegistered() async -> Bool
    func register() async throws
    func unregister() async throws
}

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
