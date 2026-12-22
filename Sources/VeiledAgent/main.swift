import Darwin
import Foundation
@preconcurrency import UserNotifications
import VeiledCore

/// Writes a warning to standard error.
private func warn(_ message: String) {
    FileHandle.standardError.write(Data("warning: \(message)\n".utf8))
}

/// Posts the notice with the app's identity when the agent runs inside the app
/// bundle. A bare package executable has no bundle identifier, and the
/// notification center refuses to run without one.
private func post(_ notice: ScanNotice) {
    guard Bundle.main.bundleIdentifier != nil else { return }
    let center = UNUserNotificationCenter.current()
    let content = UNMutableNotificationContent()
    content.title = notice.title
    content.body = notice.body
    let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
    let done = DispatchSemaphore(value: 0)
    center.requestAuthorization(options: [.alert]) { granted, error in
        if let error {
            warn("could not request notification permission: \(error.localizedDescription)")
            done.signal()
        } else if !granted {
            warn("notifications are not allowed")
            done.signal()
        } else {
            center.add(request) { error in
                if let error {
                    warn("could not post the notification: \(error.localizedDescription)")
                }
                done.signal()
            }
        }
    }
    if done.wait(timeout: .now() + 10) == .timedOut {
        warn("the notification was not posted in time")
    }
}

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
    let summary = ScanSummary(date: .now, applied: 0, returned: 0, error: message)
    do {
        try CoreStore(directory: CoreStore.dataDirectory()).saveScanSummary(summary)
    } catch {
        warn("could not save the scan summary: \(error.localizedDescription)")
    }
    if let notice = ScanNotice(summary: summary) {
        post(notice)
    }
    exit(1)
}

let cli = executableURL().deletingLastPathComponent().appendingPathComponent(AgentService.programName)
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

do {
    if let summary = try CoreStore(directory: CoreStore.dataDirectory()).loadScanSummary(),
       let notice = ScanNotice(summary: summary) {
        post(notice)
    }
} catch {
    warn("could not read the scan summary: \(error.localizedDescription)")
}
