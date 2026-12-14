import Foundation

/// Manages the `veiled` command link in PATH that the app creates on a direct
/// download: the dashboard option activates or deactivates it. The link is a
/// symlink to the CLI inside the running bundle (`Contents/MacOS/veiled`), the
/// same program the agent runs.
public struct PathLink: Sendable {
    /// The command name the link exposes in PATH.
    public static let commandName = "veiled"

    /// The default location of the link: `/usr/local/bin`, in the default PATH.
    public static let defaultDirectory = URL(fileURLWithPath: "/usr/local/bin", isDirectory: true)

    /// The link: the directory joined with the command name.
    public let linkURL: URL

    /// The CLI inside the running bundle the link points at.
    public let programURL: URL

    /// The link controller for `directory`, pointing at the bundle's CLI unless
    /// another program is given (tests).
    public init(directory: URL = Self.defaultDirectory, programURL: URL? = nil) {
        linkURL = directory.appending(path: Self.commandName)
        self.programURL = programURL ?? Bundle.main.bundleURL
            .appending(path: "Contents/MacOS/\(Self.commandName)")
    }

    /// Whether the app's link is in place: it exists and points at the program.
    public var isActive: Bool {
        guard let destination = try? FileManager.default.destinationOfSymbolicLink(atPath: linkURL.path) else {
            return false
        }
        return destination == programURL.path
    }

    /// Creates the link so `veiled` resolves through PATH. An active link stays as it is.
    public func activate() throws {
        guard !isActive else { return }
        try FileManager.default.createSymbolicLink(at: linkURL, withDestinationURL: programURL)
    }

    /// Removes the link so `veiled` stops resolving through the app. Without the
    /// link, deactivation changes nothing.
    public func deactivate() throws {
        guard isActive else { return }
        try FileManager.default.removeItem(at: linkURL)
    }
}
