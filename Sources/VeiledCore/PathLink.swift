import Foundation

public struct PathLink: Sendable {
    public static let commandName = "veiled"

    /// Prefers `/usr/local/bin`, then Homebrew's bin, then `~/.local/bin` when present
    /// in PATH; falls back to `/usr/local/bin` when none is available. The first read
    /// waits for the login shell, so it happens off the main thread.
    public static let defaultDirectory = resolveDefaultDirectory()

    public static let automaticActivationDisabledKey = "pathLinkAutomaticActivationDisabled"

    public let linkURL: URL

    public let programURL: URL

    private let homebrewPrefixes: [URL]

    public init(
        directory: URL = Self.defaultDirectory,
        programURL: URL? = nil,
        homebrewPrefixes: [URL] = [
            URL(fileURLWithPath: "/opt/homebrew", isDirectory: true),
            URL(fileURLWithPath: "/usr/local", isDirectory: true)
        ]
    ) {
        linkURL = directory.appending(path: Self.commandName)
        self.programURL = programURL ?? Bundle.main.bundleURL
            .appending(path: "Contents/MacOS/\(AgentService.programName)")
        self.homebrewPrefixes = homebrewPrefixes
    }

    static func resolveDefaultDirectory(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        loginShell: URL = LoginShell.userShell,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        programURL: URL = Bundle.main.bundleURL.appending(path: "Contents/MacOS/\(AgentService.programName)"),
        fileManager: FileManager = .default,
        systemDirectories: [URL] = [
            URL(fileURLWithPath: "/usr/local/bin", isDirectory: true),
            URL(fileURLWithPath: "/opt/homebrew/bin", isDirectory: true),
        ]
    ) -> URL {
        let searchPath = LoginShell.searchPath(shell: loginShell, environment: environment) ?? ""
        let pathDirectories = Set(searchPath.split(separator: ":").map(String.init))
        let candidates: [(URL, Bool)] = [
            (systemDirectories[0], true),
            (systemDirectories[1], false),
            (homeDirectory.appending(path: ".local/bin"), false),
        ]
        let program = programURL.standardizedFileURL.resolvingSymlinksInPath().path

        var isDirectory: ObjCBool = false
        for (directory, alwaysConsidered) in candidates {
            guard alwaysConsidered || pathDirectories.contains(directory.path),
                  fileManager.fileExists(atPath: directory.path, isDirectory: &isDirectory),
                  isDirectory.boolValue,
                  fileManager.isWritableFile(atPath: directory.path)
            else { continue }

            let linkURL = directory.appending(path: Self.commandName)
            if let destination = try? fileManager.destinationOfSymbolicLink(atPath: linkURL.path) {
                let target = URL(fileURLWithPath: destination, relativeTo: linkURL.deletingLastPathComponent())
                    .standardizedFileURL.resolvingSymlinksInPath().path
                guard target == program else { continue }
            } else if fileManager.fileExists(atPath: linkURL.path) {
                continue
            }
            return directory
        }
        return systemDirectories[0]
    }

    private var isCaskManaged: Bool {
        homebrewPrefixes.contains { prefix in
            let cask = prefix.appending(path: "Caskroom/\(Self.commandName)")
            let caskLink = prefix.appending(path: "bin/\(Self.commandName)")
            return FileManager.default.fileExists(atPath: cask.path)
                && (try? FileManager.default.destinationOfSymbolicLink(atPath: caskLink.path)) != nil
        }
    }

    public var isActive: Bool {
        guard let destination = try? FileManager.default.destinationOfSymbolicLink(atPath: linkURL.path) else {
            return false
        }
        return destination == programURL.path
    }

    /// An active link stays as it is.
    public func activate() throws {
        guard !isActive, !isCaskManaged else { return }
        try FileManager.default.createSymbolicLink(at: linkURL, withDestinationURL: programURL)
    }

    /// Without the link, deactivation changes nothing.
    public func deactivate() throws {
        guard isActive, !isCaskManaged else { return }
        try FileManager.default.removeItem(at: linkURL)
    }
}
