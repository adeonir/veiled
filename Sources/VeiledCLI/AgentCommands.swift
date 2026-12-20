import Foundation
import VeiledCore

func startAgent() throws {
    let agent = AgentService()
    guard !agent.isRegistered else {
        UserDefaults.standard.set(false, forKey: AgentLaunchRefresh.pendingRefreshKey)
        print("Daemon is already running.")
        return
    }
    try agent.register()
    UserDefaults.standard.set(false, forKey: AgentLaunchRefresh.pendingRefreshKey)
    print("Daemon activated.")
    if try CoreStore(directory: CoreStore.dataDirectory()).loadRegistry().paths.isEmpty {
        try agent.launchProgram(arguments: ["run"])
    }
}

func stopAgent() throws {
    let agent = AgentService()
    guard agent.isRegistered else {
        UserDefaults.standard.set(false, forKey: AgentLaunchRefresh.pendingRefreshKey)
        print("Daemon is not running.")
        return
    }
    try agent.unregister()
    UserDefaults.standard.set(false, forKey: AgentLaunchRefresh.pendingRefreshKey)
    print("Daemon deactivated.")
}
