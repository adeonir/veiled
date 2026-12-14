import Foundation
import VeiledCore

func startAgent() throws {
    let agent = AgentService()
    guard !agent.isRegistered else {
        print("Daemon is already running.")
        return
    }
    try agent.register()
    print("Daemon activated.")
    if try CoreStore(directory: CoreStore.dataDirectory()).loadRegistry().paths.isEmpty {
        try agent.launchProgram(arguments: ["run"])
    }
}

func stopAgent() throws {
    let agent = AgentService()
    guard agent.isRegistered else {
        print("Daemon is not running.")
        return
    }
    try agent.unregister()
    print("Daemon deactivated.")
}
