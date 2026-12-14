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

    public var binaryPath: String? {
        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let properties = plist as? [String: Any] else { return nil }
        return properties["Program"] as? String ?? (properties["ProgramArguments"] as? [String])?.first
    }
}
