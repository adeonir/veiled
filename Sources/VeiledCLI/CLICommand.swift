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
    let migration = LegacyAgentMigration.migrate()
    if let failure = migration.failure {
        FileHandle.standardError.write(Data("warning: \(failure)\n".utf8))
    }
    switch invocation.command {
    case .start: try startAgent()
    case .stop: try stopAgent()
    case .run(let dryRun): try RunScan.execute(dryRun: dryRun, verbose: invocation.verbose)
    case .list: try listExclusions()
    case .reset(let yes): try ExclusionCommands().reset(yes: yes)
    case .add(let path): try ExclusionCommands().add(path)
    case .remove(let path): try ExclusionCommands().remove(path, verbose: invocation.verbose)
    case .status(let refresh): showStatus(refresh: refresh)
    case .update:
        let endpoint = debugReleaseEndpoint() ?? ReleaseChecker.latestReleaseURL
        if let latest = try await ReleaseChecker().latestVersion(comparedTo: veiledVersion, endpoint: endpoint) {
            print("Update available: \(veiledVersion) → \(latest)")
        } else {
            print("Already up to date (\(veiledVersion)).")
        }
    }
}

/// The local endpoint the integration tests serve releases from; a release build ignores it.
private func debugReleaseEndpoint() -> URL? {
    #if DEBUG
    guard let value = ProcessInfo.processInfo.environment["VEILED_RELEASES_URL"],
          let url = URL(string: value), url.scheme == "http", url.host == "127.0.0.1" else { return nil }
    return url
    #else
    return nil
    #endif
}
