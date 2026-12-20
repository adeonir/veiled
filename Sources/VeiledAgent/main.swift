import Darwin
import Foundation
import VeiledCore

/// The scheduled agent launchd starts: it runs the embedded CLI's `run` command
/// and, when the run fails before recording a summary, replaces the state file's
/// summary with the failure so the dashboard shows it.
private func executableURL() -> URL {
    var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
    var size = UInt32(buffer.count)
    if _NSGetExecutablePath(&buffer, &size) == 0 {
        let path = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return URL(fileURLWithPath: String(decoding: path, as: UTF8.self)).resolvingSymlinksInPath()
    }
    return URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
}

private func recordFailure(_ message: String) -> Never {
    do {
        try CoreStore(directory: CoreStore.dataDirectory())
            .saveScanSummary(ScanSummary(date: .now, applied: 0, returned: 0, error: message))
    } catch {
        FileHandle.standardError.write(
            Data("warning: could not save the scan summary: \(error.localizedDescription)\n".utf8))
    }
    exit(1)
}

let cli = executableURL().deletingLastPathComponent().appendingPathComponent("veiled")
let process = Process()
process.executableURL = cli
process.arguments = ["run"]
let errors = Pipe()
process.standardError = errors

do {
    try process.run()
} catch {
    let message = "the embedded CLI could not be started: \(error.localizedDescription)"
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    recordFailure(message)
}

let errorData = errors.fileHandleForReading.readDataToEndOfFile()
if !errorData.isEmpty {
    FileHandle.standardError.write(errorData)
}
process.waitUntilExit()

guard process.terminationReason == .exit, process.terminationStatus == 0 else {
    let text = String(decoding: errorData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    let fallback = process.terminationReason == .uncaughtSignal
        ? "the scan failed (signal \(process.terminationStatus))"
        : "the scan failed (exit code \(process.terminationStatus))"
    if text.isEmpty {
        FileHandle.standardError.write(Data("error: \(fallback)\n".utf8))
    }
    recordFailure(text.isEmpty ? fallback : text)
}
