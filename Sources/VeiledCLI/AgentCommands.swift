import Foundation
import VeiledCore

private func currentAgent() -> LaunchAgent {
    LaunchAgent(home: ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory())
}

func startAgent() throws {
    let agent = currentAgent()
    guard !agent.isInstalled else {
        print("Daemon is already running.")
        return
    }
    let binary = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL.resolvingSymlinksInPath()
    let directory = CoreStore.dataDirectory()
    try agent.install(binary: binary.path, logDirectory: directory)
    print("Daemon activated.")
    if try CoreStore(directory: directory).loadRegistry().paths.isEmpty {
        try agent.runNow()
    }
}

func stopAgent() throws {
    let agent = currentAgent()
    guard agent.isInstalled else {
        print("Daemon is not running.")
        return
    }
    try agent.uninstall()
    print("Daemon deactivated.")
}
