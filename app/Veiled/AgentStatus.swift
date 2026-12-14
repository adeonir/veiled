import Darwin
import Foundation

/// Whether the daily agent is loaded, checked the way the package's controller
/// does: asking `launchctl` for the service. The agent registration moves to
/// SMAppService in its own task; that change updates this reader too.
struct AgentStatusReader {
    static let label = "com.veiled.agent"

    var isDailyAgentLoaded: Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["launchctl", "print", "gui/\(getuid())/\(Self.label)"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationReason == .exit && process.terminationStatus == 0
        } catch {
            return false
        }
    }
}
