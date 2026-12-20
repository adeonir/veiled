import Foundation
import Observation
import VeiledCore

/// The update check's states: the initial offer, the check while it runs, the
/// newer version it found, and the up-to-date conclusion. The check does not
/// install; installation arrives with the distribution spec.
enum UpdateCheckState: Equatable {
    case initial
    case checking
    case available(String)
    case upToDate
}

/// The updates pane's state: the installed version, the update check, and the
/// option that toggles the `veiled` command link in PATH.
@MainActor
@Observable
final class UpdatesModel {
    private(set) var check = UpdateCheckState.initial
    /// The last check failed: the pane reports it and offers retrying, while
    /// the check button stays in its initial state so it can run again.
    private(set) var checkFailed = false
    private(set) var pathLinkActive: Bool
    private(set) var pathLinkError: String?

    private let link: PathLink
    private let environment: [String: String]

    init(
        link: PathLink? = nil,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.link = link ?? PathLink(directory: Self.linkDirectory(environment: environment))
        self.environment = environment
        pathLinkActive = self.link.isActive
    }

    /// The installed version the pane shows: the running bundle's version.
    var installedVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "0.0.0"
    }

    /// Runs the update check off the main thread and moves the button through its
    /// states: initial, checking, then up-to-date or the available version. A
    /// failed check returns the button to the initial state and reports the failure.
    func checkForUpdates() async {
        checkFailed = false
        check = .checking
        if let result = await Self.check(environment: environment, current: installedVersion) {
            check = result
        } else {
            check = .initial
            checkFailed = true
        }
    }

    /// Activates or deactivates the `veiled` command link in PATH that the app
    /// creates. A failed change leaves the toggle following the link and surfaces
    /// the reason, the way the sibling panes report their errors.
    func setPathLink(_ active: Bool) {
        do {
            if active {
                try link.activate()
            } else {
                try link.deactivate()
            }
            UserDefaults.standard.set(!active, forKey: PathLink.automaticActivationDisabledKey)
            pathLinkError = nil
        } catch {
            pathLinkError = active
                ? "Could not install the veiled command"
                : "Could not remove the veiled command"
        }
        pathLinkActive = link.isActive
    }

    /// The update check: the `VEILED_UPDATE` environment pins the result for UI
    /// tests (`upToDate`, `checking`, `failure`, or a version); without it the
    /// ReleaseChecker queries GitHub Releases off the main thread. `nil` means the
    /// check failed.
    static func check(environment: [String: String], current: String) async -> UpdateCheckState? {
        switch environment["VEILED_UPDATE"] {
        case "upToDate":
            return .upToDate
        case "checking":
            try? await Task.sleep(for: .seconds(60))
            return .upToDate
        case "failure":
            return nil
        case let version? where !version.isEmpty:
            return .available(version)
        default:
            break
        }
        do {
            let latest = try await Task.detached(priority: .utility) {
                try await ReleaseChecker().latestVersion(comparedTo: current)
            }.value
            return latest.map(UpdateCheckState.available) ?? .upToDate
        } catch {
            return nil
        }
    }

    /// The link's directory: the `VEILED_PATH_LINK` environment pins it for UI
    /// tests; without it the link lives in the default PATH location.
    private static func linkDirectory(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL {
        environment["VEILED_PATH_LINK"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? PathLink.defaultDirectory
    }
}
