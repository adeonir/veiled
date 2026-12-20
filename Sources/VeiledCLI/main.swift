import Darwin
import Foundation
import VeiledCore

let veiledVersion = VeiledVersion.current()

do {
    switch try CLIRequest.parse(Array(CommandLine.arguments.dropFirst())) {
    case .output(let text):
        print(text)
    case .execute(let invocation):
        try await execute(invocation)
    }
} catch let error as CLIUsageError {
    FileHandle.standardError.write(Data("error: \(error.message)\n".utf8))
    exit(2)
} catch {
    FileHandle.standardError.write(Data("error: \(error.localizedDescription)\n".utf8))
    exit(1)
}
