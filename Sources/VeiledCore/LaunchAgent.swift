import Darwin
import Foundation

public struct LaunchAgent {
    private static let label = "com.veiled.agent"
    private let plistURL: URL

    public init(home: String) {
        plistURL = URL(fileURLWithPath: home).appending(path: "Library/LaunchAgents/\(Self.label).plist")
    }

    public var isInstalled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    public var isLoaded: Bool {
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

    public func install(binary: String, logDirectory: URL) throws {
        try FileManager.default.createDirectory(at: plistURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: logDirectory, withIntermediateDirectories: true)
        let properties: [String: Any] = [
            "Label": Self.label,
            "ProgramArguments": [binary, "run"],
            "StartCalendarInterval": ["Hour": 3, "Minute": 0],
            "RunAtLoad": false,
            "StandardOutPath": logDirectory.appending(path: "stdout.log").path,
            "StandardErrorPath": logDirectory.appending(path: "stderr.log").path,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: properties, format: .xml, options: 0)
        try data.write(to: plistURL, options: .atomic)
        do {
            try launchctl(["bootstrap", "gui/\(getuid())", plistURL.path])
        } catch {
            try? FileManager.default.removeItem(at: plistURL)
            throw error
        }
    }

    public func runNow() throws {
        try launchctl(["kickstart", serviceTarget])
    }

    public func uninstall() throws {
        do {
            try launchctl(["bootout", serviceTarget], allowMissing: true)
        } catch {
            try? launchctl(["kill", "SIGTERM", serviceTarget])
            try launchctl(["bootout", serviceTarget], allowMissing: true)
        }
        if isInstalled { try FileManager.default.removeItem(at: plistURL) }
    }

    private var serviceTarget: String { "gui/\(getuid())/\(Self.label)" }

    private func launchctl(_ arguments: [String], allowMissing: Bool = false) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["launchctl"] + arguments
        process.standardOutput = FileHandle.nullDevice
        let errors = Pipe()
        process.standardError = errors
        try process.run()
        let data = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationReason != .exit || process.terminationStatus != 0 else { return }
        let reason = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if allowMissing && reason.contains("Could not find service") { return }
        throw LaunchAgentError(message: "launchctl \(arguments[0]) failed: \(reason)")
    }

    public var binaryPath: String? {
        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let properties = plist as? [String: Any] else { return nil }
        return properties["Program"] as? String ?? (properties["ProgramArguments"] as? [String])?.first
    }
}

private struct LaunchAgentError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
