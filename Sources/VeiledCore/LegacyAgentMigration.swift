import Foundation

/// Replaces the LaunchAgent the pre-SMAppService CLI installed in `~/Library/LaunchAgents`
/// with the SMAppService registration, preserving whether the schedule was active.
public enum LegacyAgentMigration {
    public static let label = "com.veiled.agent"

    public struct Outcome: Equatable {
        public let migrated: Bool
        public let wasActive: Bool
        public let failure: String?
    }

    public struct Operations {
        public var isLoaded: (String) -> Bool
        public var bootout: (String) -> Void
        public var register: () throws -> Void

        public init(
            isLoaded: @escaping (String) -> Bool,
            bootout: @escaping (String) -> Void,
            register: @escaping () throws -> Void
        ) {
            self.isLoaded = isLoaded
            self.bootout = bootout
            self.register = register
        }

        public static var live: Operations {
            Operations(
                isLoaded: { target in
                    runLaunchctl(arguments: ["print", target]) == 0
                },
                bootout: { target in
                    _ = runLaunchctl(arguments: ["bootout", target])
                },
                register: {
                    try AgentService().register()
                }
            )
        }

        private static func runLaunchctl(arguments: [String]) -> Int32 {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
            process.arguments = arguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            do {
                try process.run()
            } catch {
                return -1
            }
            process.waitUntilExit()
            return process.terminationStatus
        }
    }

    public static func plistURL(home: URL) -> URL {
        home.appending(path: "Library/LaunchAgents/\(label).plist")
    }

    /// The account home where the pre-SMAppService CLI installed its plist. `HOME` wins
    /// because Foundation's home lookup ignores it on macOS, which would make the
    /// migration touch the real account when a process runs with an overridden home.
    public static func defaultHome(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL {
        if let home = environment["HOME"], !home.isEmpty {
            return URL(fileURLWithPath: home)
        }
        return URL(fileURLWithPath: NSHomeDirectory())
    }

    @discardableResult
    public static func migrate(
        home: URL = LegacyAgentMigration.defaultHome(),
        operations: Operations = .live
    ) -> Outcome {
        let plist = plistURL(home: home)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: plist.path, isDirectory: &isDirectory),
              !isDirectory.boolValue
        else {
            return Outcome(migrated: false, wasActive: false, failure: nil)
        }

        let target = "gui/\(getuid())/\(label)"
        let wasActive = operations.isLoaded(target)
        operations.bootout(target)

        do {
            try FileManager.default.removeItem(at: plist)
        } catch {
            return Outcome(
                migrated: false,
                wasActive: wasActive,
                failure: "could not remove the legacy agent plist: \(error.localizedDescription)"
            )
        }

        guard wasActive else {
            return Outcome(migrated: true, wasActive: false, failure: nil)
        }

        do {
            try operations.register()
            return Outcome(migrated: true, wasActive: true, failure: nil)
        } catch {
            return Outcome(
                migrated: true,
                wasActive: true,
                failure: "could not register the agent: \(error.localizedDescription)"
            )
        }
    }
}
