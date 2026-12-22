import Foundation
import Observation
import Sparkle
import VeiledCore

enum UpdateStatus: Equatable {
    case idle
    case checking
    case upToDate
    case available(version: String)
    case failed
}

enum UpdateCheckEvent: Equatable {
    case started
    case found(version: String)
    case notFound(isLatest: Bool)
    case failed
    case finished
}

@MainActor
@Observable
final class UpdatesModel {
    private(set) var updateStatus = UpdateStatus.idle
    private(set) var lastUpdateCheck: Date?
    private(set) var pathLinkActive = false
    private(set) var pathLinkError: String?

    private var link: PathLink?
    private let environment: [String: String]
    private let updater: SPUStandardUpdaterController
    /// Kept here because Sparkle holds its delegate weakly.
    private let observer: UpdateCheckObserver
    private var statusBeforeCheck = UpdateStatus.idle

    static let shared = UpdatesModel()

    init(
        link: PathLink? = nil,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        startingUpdater: Bool = false
    ) {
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

    var installedVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "0.0.0"
    }

    func start() {
        guard !isTestEnvironment else { return }
        updater.startUpdater()
    }

    func checkForUpdates() {
        updater.checkForUpdates(nil)
    }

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
