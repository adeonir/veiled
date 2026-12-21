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
    private(set) var pathLinkActive = false
    private(set) var pathLinkError: String?

    /// Nil until the link's folder is known, which waits for the login shell.
    private var link: PathLink?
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
        // `VEILED_PATH_LINK` pins the link's folder for UI tests.
        self.link = link ?? environment["VEILED_PATH_LINK"].map {
            PathLink(directory: URL(fileURLWithPath: $0, isDirectory: true))
        }
        self.environment = environment
        updater = SPUStandardUpdaterController(
            startingUpdater: startingUpdater,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
        pathLinkActive = self.link?.isActive ?? false
    }

    var pathLinkReady: Bool { link != nil }

    /// Finds the link's folder off the main actor, since that starts the login shell,
    /// then shows the link's state. With `installing`, it also creates the link.
    func resolvePathLink(installing: Bool) async {
        let resolved: PathLink
        if let link {
            resolved = link
        } else {
            resolved = await Task.detached { PathLink() }.value
        }
        link = resolved
        if installing {
            do {
                try resolved.activate()
            } catch {
                FileHandle.standardError.write(Data("warning: could not install the veiled command: \(error.localizedDescription)\n".utf8))
            }
        }
        pathLinkActive = resolved.isActive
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
        guard let link else { return }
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
}
