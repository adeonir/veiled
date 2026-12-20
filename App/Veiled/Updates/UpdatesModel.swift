import Foundation
import Observation
import Sparkle
import VeiledCore

/// The updates pane's state: the installed version and the option that toggles
/// the `veiled` command link in PATH. Sparkle runs the background version
/// checks against the appcast and presents the update decision; the person
/// installs only by choosing Install Update.
@MainActor
@Observable
final class UpdatesModel {
    private(set) var pathLinkActive: Bool
    private(set) var pathLinkError: String?

    private let link: PathLink
    private let environment: [String: String]
    private let updater: SPUStandardUpdaterController

    /// One model for the app: the updater must outlive the dashboard's updates
    /// pane so background checks keep running while the pane is closed.
    static let shared = UpdatesModel()

    init(
        link: PathLink? = nil,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        startingUpdater: Bool = false
    ) {
        self.link = link ?? PathLink(directory: Self.linkDirectory(environment: environment))
        self.environment = environment
        updater = SPUStandardUpdaterController(
            startingUpdater: startingUpdater,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
        pathLinkActive = self.link.isActive
    }

    /// The installed version the pane shows: the running bundle's version.
    var installedVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "0.0.0"
    }

    /// Starts Sparkle's scheduled background checks. Tests keep the app offline.
    func start() {
        guard !isTestEnvironment else { return }
        updater.startUpdater()
    }

    /// Opens Sparkle's update check and, when an update is found, its window
    /// that offers Install Update, Skip This Version, and Remind Me Later.
    func checkForUpdates() {
        updater.checkForUpdates(nil)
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
            if !isTestEnvironment {
                UserDefaults.standard.set(!active, forKey: PathLink.automaticActivationDisabledKey)
            }
            pathLinkError = nil
        } catch {
            pathLinkError = active
                ? "Could not install the veiled command"
                : "Could not remove the veiled command"
        }
        pathLinkActive = link.isActive
    }

    private var isTestEnvironment: Bool {
        environment["VEILED_UI_TEST"] == "1"
            || environment["XCTestConfigurationFilePath"] != nil
            || environment["XCTestBundlePath"] != nil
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
