import Foundation
import VeiledCore

/// What `start` and `stop` change on the machine, so a test can stand in for the system service.
struct AgentOperations {
    var isRegistered: () -> Bool
    var register: () throws -> Void
    var unregister: () throws -> Void
    var launchProgram: ([String]) throws -> Void
    var clearPendingRefresh: () -> Void

    static var live: AgentOperations {
        let agent = AgentService()
        return AgentOperations(
            isRegistered: { agent.isRegistered },
            register: { try agent.register() },
            unregister: { try agent.unregister() },
            launchProgram: { try agent.launchProgram(arguments: $0) },
            clearPendingRefresh: { UserDefaults.standard.set(false, forKey: AgentLaunchRefresh.pendingRefreshKey) }
        )
    }
}

func startAgent(
    operations: AgentOperations = .live,
    store: CoreStore = CoreStore(directory: CoreStore.dataDirectory())
) throws {
    guard !operations.isRegistered() else {
        operations.clearPendingRefresh()
        print("Daemon is already running.")
        return
    }
    try operations.register()
    operations.clearPendingRefresh()
    print("Daemon activated.")
    if try store.loadRegistry().paths.isEmpty {
        try operations.launchProgram(["run"])
    }
}

func stopAgent(operations: AgentOperations = .live) throws {
    guard operations.isRegistered() else {
        operations.clearPendingRefresh()
        print("Daemon is not running.")
        return
    }
    try operations.unregister()
    operations.clearPendingRefresh()
    print("Daemon deactivated.")
}
