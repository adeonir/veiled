import Foundation
import ServiceManagement

/// Registers the daily agent with SMAppService, using the plist the running bundle carries.
///
/// The controller follows the BundleProgram semantics: the plist is a file inside the bundle at
/// `Contents/Library/LaunchAgents/com.veiled.agent.plist`, and the program it points at is the
/// agent inside the same bundle (`Contents/MacOS/VeiledAgent`), which runs the CLI beside it.
/// The bundle owns the plist's content; the controller only queries, registers, unregisters,
/// and launches the program.
///
/// Once the bundle exists, the app side must place the plist named `com.veiled.agent.plist`
/// inside `Contents/Library/LaunchAgents` with the label `com.veiled.agent`, `BundleProgram`
/// and `ProgramArguments` pointing at `Contents/MacOS/VeiledAgent`,
/// `StartCalendarInterval` at hour 3 and minute 0, and `RunAtLoad` false. The plist carries no
/// log paths: launchd refuses the home-relative ones the data directory needs (`EX_CONFIG`),
/// and the absolute path is not known until the bundle is installed.
public struct AgentService {
    public static let label = "com.veiled.agent"
    private static let plistName = "\(Self.label).plist"
    /// The file name of the CLI inside the bundle. It differs from the `veiled` command because
    /// `Contents/MacOS/Veiled` is the app, the same file on a case-insensitive filesystem.
    public static let programName = "veiled-cli"

    private let service: SMAppService

    /// The bundle the CLI actually runs from: a symlinked executable (the PATH link) resolves
    /// to the bundle that owns the target, not to the directory holding the link. Without a
    /// bundle the running directory stands in, matching the pre-bundle diagnostics.
    private var bundleURL: URL {
        Self.bundleRoot(ofExecutable: Bundle.main.executableURL) ?? Bundle.main.bundleURL
    }

    /// Resolves the bundle root that owns an executable: the deepest ancestor directory whose
    /// `Contents` child contains the (symlink-resolved) executable. Nil when the path holds
    /// no bundle, such as a SwiftPM build product.
    public static func bundleRoot(ofExecutable url: URL?) -> URL? {
        guard let url else { return nil }
        let resolved = url.resolvingSymlinksInPath().standardizedFileURL
        let parts = resolved.pathComponents
        guard let index = parts.firstIndex(of: "Contents"), index > 1 else { return nil }
        let root = "/" + parts[1..<index].joined(separator: "/")
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root, isDirectory: &isDirectory), isDirectory.boolValue else {
            return nil
        }
        return URL(fileURLWithPath: root, isDirectory: true)
    }

    /// The agent service of the running bundle.
    public init() {
        service = SMAppService.agent(plistName: Self.plistName)
    }

    /// The plist inside the bundle that the registration uses.
    public var plistURL: URL {
        bundleURL.appending(path: "Contents/Library/LaunchAgents/\(Self.plistName)")
    }

    /// The CLI inside the bundle that the agent runs.
    public var programURL: URL {
        bundleURL.appending(path: "Contents/MacOS/\(Self.programName)")
    }

    /// The registration state the framework reports.
    public var state: SMAppService.Status { service.status }

    /// Whether the service has a registration, eligible to run or awaiting approval.
    public var isRegistered: Bool {
        switch state {
        case .enabled, .requiresApproval: true
        case .notRegistered, .notFound: false
        @unknown default: false
        }
    }

    /// Registers the agent so launchd runs it on the schedule the plist defines. The plist must
    /// be inside the running bundle; without it the framework refuses the registration.
    public func register() throws {
        try service.register()
    }

    /// Unregisters the agent so launchd stops scheduling it. A registration that is already
    /// gone clears nothing and succeeds.
    public func unregister() throws {
        do {
            try service.unregister()
        } catch let error as NSError where error.domain == "SMAppServiceErrorDomain" && error.code == kSMErrorJobNotFound {
            return
        }
    }

    /// Launches the program once, detached from the schedule: the initial scan after the
    /// registration, so an activation with an empty registry does not wait for the next 3 a.m.
    /// The scan's output follows the plist's log paths only when launchd starts it.
    public func launchProgram(arguments: [String]) throws {
        let process = Process()
        process.executableURL = programURL
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }
}
