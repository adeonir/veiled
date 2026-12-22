import Foundation
import ServiceManagement

/// The plist carries no log paths: launchd refuses the home-relative ones the data directory
/// needs (`EX_CONFIG`), and the absolute path is not known until the bundle is installed.
public struct AgentService {
    public static let label = "com.veiled.agent"
    private static let plistName = "\(Self.label).plist"
    /// It differs from the `veiled` command because `Contents/MacOS/Veiled` is the app, the
    /// same file on a case-insensitive filesystem.
    public static let programName = "veiled-cli"

    private let service: SMAppService

    private var bundleURL: URL {
        Self.bundleRoot(ofExecutable: Bundle.main.executableURL) ?? Bundle.main.bundleURL
    }

    /// Nil when the path holds no bundle, such as a SwiftPM build product.
    public static func bundleRoot(ofExecutable url: URL?) -> URL? {
        guard let url else { return nil }
        let resolved = url.resolvingSymlinksInPath().standardizedFileURL
        let parts = resolved.pathComponents
        guard let index = parts.lastIndex(of: "Contents"), index > 1 else { return nil }
        let root = "/" + parts[1..<index].joined(separator: "/")
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root, isDirectory: &isDirectory), isDirectory.boolValue else {
            return nil
        }
        return URL(fileURLWithPath: root, isDirectory: true)
    }

    public init() {
        service = SMAppService.agent(plistName: Self.plistName)
    }

    public var plistURL: URL {
        bundleURL.appending(path: "Contents/Library/LaunchAgents/\(Self.plistName)")
    }

    public var programURL: URL {
        bundleURL.appending(path: "Contents/MacOS/\(Self.programName)")
    }

    public var state: SMAppService.Status { service.status }

    /// Whether the service has a registration, eligible to run or awaiting approval.
    public var isRegistered: Bool {
        switch state {
        case .enabled, .requiresApproval: true
        case .notRegistered, .notFound: false
        @unknown default: false
        }
    }

    /// The plist must be inside the running bundle; without it the framework refuses the
    /// registration.
    public func register() throws {
        try service.register()
    }

    /// A registration that is already gone clears nothing and succeeds.
    public func unregister() throws {
        do {
            try service.unregister()
        } catch let error as NSError where error.domain == "SMAppServiceErrorDomain" && error.code == kSMErrorJobNotFound {
            return
        }
    }

    public func launchProgram(arguments: [String]) throws {
        let process = Process()
        process.executableURL = programURL
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }
}
