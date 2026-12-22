import Foundation
import Observation
import Sparkle
import VeiledCore

/// The result of the update check, as the updates pane shows it.
enum UpdateStatus: Equatable {
    /// No result to show: the pane shows the time of the last check.
    case idle
    case checking
    case upToDate
    case available(version: String)
    case failed
}

/// What Sparkle reports while it checks for an update.
enum UpdateCheckEvent: Equatable {
    case started
    case found(version: String)
    /// `isLatest` is false when a newer version exists but is not offered, such as
    /// one the person skipped or one that needs a newer macOS.
    case notFound(isLatest: Bool)
    case failed
    case finished
}

/// The updates pane's state: the installed version, the result of the update
/// check, and the option that toggles the `veiled` command link in PATH. Sparkle runs the background version
/// checks against the appcast and presents the update decision; the person
/// installs only by choosing Install Update.
@MainActor
@Observable
final class UpdatesModel {
    private(set) var updateStatus = UpdateStatus.idle
    private(set) var lastUpdateCheck: Date?
    private(set) var pathLinkActive = false
    private(set) var pathLinkError: String?

    /// Nil until the link's folder is known, which waits for the login shell.
    private var link: PathLink?
    private let environment: [String: String]
    private let updater: SPUStandardUpdaterController
    /// Kept here because Sparkle holds its delegate weakly.
    private let observer: UpdateCheckObserver
    /// The status a check that ends without a result returns to.
    private var statusBeforeCheck = UpdateStatus.idle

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
        observer = UpdateCheckObserver()
        updater = SPUStandardUpdaterController(
            startingUpdater: startingUpdater,
            updaterDelegate: observer,
            userDriverDelegate: nil
        )
        lastUpdateCheck = updater.updater.lastUpdateCheckDate
        pathLinkActive = self.link?.isActive ?? false
        observer.onEvent = { [weak self] in self?.receive($0) }
    }

    /// Follows a check, whether the person or Sparkle's schedule started it. A failure
    /// after an update was found, such as its download, leaves the update available.
    func receive(_ event: UpdateCheckEvent) {
        switch event {
        case .started:
            statusBeforeCheck = updateStatus
            updateStatus = .checking
        case .found(let version):
            updateStatus = .available(version: version)
        case .notFound(let isLatest):
            updateStatus = isLatest ? .upToDate : .idle
        case .failed:
            if updateStatus == .checking { updateStatus = .failed }
        case .finished:
            if updateStatus == .checking { updateStatus = statusBeforeCheck }
            lastUpdateCheck = updater.updater.lastUpdateCheckDate
        }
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

/// Turns Sparkle's delegate calls into the events the model follows.
@MainActor
private final class UpdateCheckObserver: NSObject, SPUUpdaterDelegate {
    var onEvent: ((UpdateCheckEvent) -> Void)?

    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        onEvent?(.started)
    }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        onEvent?(.found(version: item.displayVersionString))
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: any Error) {
        let reason = ((error as NSError).userInfo[SPUNoUpdateFoundReasonKey] as? NSNumber)
            .flatMap { SPUNoUpdateFoundReason(rawValue: $0.int32Value) }
        onEvent?(.notFound(isLatest: reason == .onLatestVersion || reason == .onNewerThanLatestVersion))
    }

    /// Sparkle also aborts when it finds no update and when the person cancels.
    func updater(_ updater: SPUUpdater, didAbortWithError error: any Error) {
        let expected: [SUError] = [.noUpdateError, .installationCanceledError, .installationAuthorizeLaterError]
        let error = error as NSError
        guard error.domain != SUSparkleErrorDomain || !expected.contains(where: { Int($0.rawValue) == error.code })
        else { return }
        onEvent?(.failed)
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?) {
        onEvent?(.finished)
    }
}
