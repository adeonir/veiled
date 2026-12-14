import Foundation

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

func execute(_ invocation: CLIInvocation) throws {
    switch invocation.command {
    case .start: throw CommandUnavailable()
    case .stop: throw CommandUnavailable()
    case .run(let dryRun): try RunScan.execute(dryRun: dryRun)
    case .list: throw CommandUnavailable()
    case .reset: throw CommandUnavailable()
    case .add: throw CommandUnavailable()
    case .remove: throw CommandUnavailable()
    case .status: throw CommandUnavailable()
    case .update: throw CommandUnavailable()
    }
}

private struct CommandUnavailable: LocalizedError {
    var errorDescription: String? { "command is not available yet" }
}
