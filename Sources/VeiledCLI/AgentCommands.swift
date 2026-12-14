import Foundation
import VeiledCore

private func currentAgent() -> LaunchAgent {
    LaunchAgent(home: ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory())
}

/// The running executable, not `argv[0]`: a bare command name resolves against the working directory.
private func currentBinary() -> URL {
    let path = Bundle.main.executableURL?.path ?? CommandLine.arguments[0]
    return URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
}

func startAgent() throws {
    let agent = currentAgent()
    guard !agent.isInstalled else {
        print("Daemon is already running.")
        return
    }
    let binary = currentBinary()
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
