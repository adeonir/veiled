import Foundation
import VeiledCore

enum CLICommand {
    case start
    case stop
    case run(dryRun: Bool)
    case list
    case reset(yes: Bool)
    case add(path: String)
    case remove(path: String)
    case status(refresh: Bool)
    case update
}

func execute(_ invocation: CLIInvocation) async throws {
    switch invocation.command {
    case .start: throw CommandUnavailable()
    case .stop: throw CommandUnavailable()
    case .run(let dryRun): try RunScan.execute(dryRun: dryRun)
    case .list: try listExclusions()
    case .reset(let yes): try ExclusionCommands().reset(yes: yes)
    case .add(let path): try ExclusionCommands().add(path)
    case .remove(let path): try ExclusionCommands().remove(path, verbose: invocation.verbose)
    case .status(let refresh): showStatus(refresh: refresh)
    case .update:
        var endpoint = ReleaseChecker.latestReleaseURL
        if let value = ProcessInfo.processInfo.environment["VEILED_RELEASES_URL"],
           let url = URL(string: value), url.scheme == "http", url.host == "127.0.0.1" {
            endpoint = url
        }
        if let latest = try await ReleaseChecker().latestVersion(comparedTo: veiledVersion, endpoint: endpoint) {
            print("Update available: \(veiledVersion) → \(latest)")
        } else {
            print("Already up to date (\(veiledVersion)).")
        }
    }
}

private struct CommandUnavailable: LocalizedError {
    var errorDescription: String? { "command is not available yet" }
}
