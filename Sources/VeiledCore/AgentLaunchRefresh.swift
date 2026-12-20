import Foundation

/// Re-registers a registered SMAppService agent when the app launches from a
/// different bundle build, such as the bundle Sparkle installed. The framework
/// requires the LaunchAgent to be unregistered and registered again after its
/// plist or executable changes. An agent the person turned off stays off.
public enum AgentLaunchRefresh {
    public static let lastBuildKey = "agentRegistrationBundleBuild"

    public struct Outcome: Equatable {
        public let refreshed: Bool
        public let failure: String?
    }

    public struct Operations {
        public var isRegistered: () -> Bool
        public var unregister: () throws -> Void
        public var register: () throws -> Void

        public init(
            isRegistered: @escaping () -> Bool,
            unregister: @escaping () throws -> Void,
            register: @escaping () throws -> Void
        ) {
            self.isRegistered = isRegistered
            self.unregister = unregister
            self.register = register
        }

        public static var live: Operations {
            let service = AgentService()
            return Operations(
                isRegistered: { service.isRegistered },
                unregister: { try service.unregister() },
                register: { try service.register() }
            )
        }
    }

    @discardableResult
    public static func refresh(
        lastBuild: String?,
        currentBuild: String?,
        operations: Operations = .live
    ) -> Outcome {
        guard let currentBuild, lastBuild != currentBuild else {
            return Outcome(refreshed: false, failure: nil)
        }
        guard operations.isRegistered() else {
            return Outcome(refreshed: false, failure: nil)
        }
        do {
            try operations.unregister()
            try operations.register()
            return Outcome(refreshed: true, failure: nil)
        } catch {
            return Outcome(
                refreshed: false,
                failure: "could not re-register the agent: \(error.localizedDescription)"
            )
        }
    }
}
