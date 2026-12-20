import Foundation
import VeiledCore

private struct UpdateError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

private final class DataBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = Data()

    func store(_ data: Data) {
        lock.lock()
        stored = data
        lock.unlock()
    }

    var value: Data {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }
}

/// Delegates the update to the `sparkle` command-line tool that Sparkle builds
/// and the app bundle ships beside the CLI. The tool checks the appcast,
/// installs the whole bundle, and replaces the app when the person runs the
/// command; this command keeps the terminal contract of the CLI.
func runUpdate(verbose: Bool) throws {
    guard let executable = Bundle.main.executableURL?.resolvingSymlinksInPath(),
          let bundle = AgentService.bundleRoot(ofExecutable: executable)
    else {
        throw UpdateError(message: "update requires the Veiled app bundle")
    }
    let sparkle = bundle.appending(path: "Contents/MacOS/sparkle")
    guard FileManager.default.isExecutableFile(atPath: sparkle.path) else {
        throw UpdateError(message: "the Sparkle updater is missing from the app bundle")
    }

    var arguments = [
        bundle.path,
        "--check-immediately",
        "--user-agent-name",
        "veiled",
    ]
    if verbose {
        arguments.append("--verbose")
    }

    let process = Process()
    process.executableURL = sparkle
    process.arguments = arguments
    let stdoutPipe = Pipe()
    let stderrPipe = Pipe()
    process.standardOutput = stdoutPipe
    process.standardError = stderrPipe
    do {
        try process.run()
    } catch {
        throw UpdateError(message: "could not run the Sparkle updater: \(error.localizedDescription)")
    }

    let stdoutBox = DataBox()
    let stderrBox = DataBox()
    let group = DispatchGroup()
    group.enter()
    DispatchQueue.global().async {
        stdoutBox.store(stdoutPipe.fileHandleForReading.readDataToEndOfFile())
        group.leave()
    }
    group.enter()
    DispatchQueue.global().async {
        stderrBox.store(stderrPipe.fileHandleForReading.readDataToEndOfFile())
        group.leave()
    }
    process.waitUntilExit()
    group.wait()

    let stdout = stdoutBox.value
    let stderr = stderrBox.value
    switch process.terminationStatus {
    case 0:
        forward(stdout: stdout, stderr: stderr)
        print("Update installed.")
    case 4:
        forward(stdout: stdout, stderr: stderr)
        print("Already up to date (\(veiledVersion)).")
    default:
        let output = diagnostic(stdout: stdout, stderr: stderr)
        let reason = failureReason(status: process.terminationStatus)
        throw UpdateError(message: output.isEmpty ? reason : output)
    }
}

private func forward(stdout: Data, stderr: Data) {
    if !stdout.isEmpty {
        FileHandle.standardOutput.write(stdout)
    }
    if !stderr.isEmpty {
        FileHandle.standardError.write(stderr)
    }
}

private func diagnostic(stdout: Data, stderr: Data) -> String {
    let error = String(decoding: stderr, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    if !error.isEmpty {
        return error
    }
    return String(decoding: stdout, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
}

private func failureReason(status: Int32) -> String {
    switch status {
    case 2: "a new major version requires a manual update"
    case 3: "the update requires user interaction"
    case 5: "the update authorization was cancelled"
    case 6: "Sparkle needs permission to check for updates"
    case 8: "no permission to replace the installed app"
    default: "the Sparkle updater exited with status \(status)"
    }
}
