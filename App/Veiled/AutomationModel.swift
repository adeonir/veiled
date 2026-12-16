import Foundation
import Observation
import VeiledCore

/// The automation pane's own state: the login item and the search and ignored
/// paths the config holds. The daily agent's state lives in `AppState`, because
/// the popover shows it too.
@MainActor
@Observable
final class AutomationModel {
    static let shared = AutomationModel()

    private(set) var loginItemActive = false
    /// The failure of the last launch-at-login toggle.
    private(set) var loginItemError: String?
    private(set) var searchPaths: [String] = []
    private(set) var ignorePaths: [String] = []
    /// The failure of the last paths edit.
    private(set) var pathsError: String?
    /// Whether a paths edit is being saved, so the add buttons hold.
    private(set) var pathsSaving = false

    private let loginItem: any LoginItemControlling
    private var loaded = false

    init(loginItem: (any LoginItemControlling)? = nil) {
        self.loginItem = loginItem ?? Self.makeLoginItem()
    }

    /// The login item controller. The UI-test scaffold swaps it for the
    /// in-memory stub, which starts unregistered.
    static func makeLoginItem(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> any LoginItemControlling {
        environment["VEILED_UI_TEST"] == "1" ? StubLoginItem() : LiveLoginItem()
    }

    /// Loads the pane's state once, on the first automation pane display.
    func loadIfNeeded() async {
        guard !loaded else { return }
        loaded = true
        loginItemActive = await loginItem.isRegistered()
        await reloadPaths()
    }

    /// Registers or unregisters the login item and refreshes its state.
    func setLoginItem(_ active: Bool) async {
        do {
            if active {
                try await loginItem.register()
            } else {
                try await loginItem.unregister()
            }
            loginItemError = nil
        } catch {
            loginItemError = active ? "Could not turn on launch at login" : "Could not turn off launch at login"
        }
        loginItemActive = await loginItem.isRegistered()
    }

    // MARK: Paths

    /// Reads the search and ignored paths the config holds, off the main thread.
    func reloadPaths() async {
        let store = CoreStore(directory: CoreStore.dataDirectory())
        do {
            let config = try await Task.detached(priority: .utility) { try store.loadConfig() }.value
            searchPaths = config.searchPaths
            ignorePaths = config.ignorePaths
            pathsError = nil
        } catch {
            pathsError = error.localizedDescription
        }
    }

    func addSearchPath(_ path: String) async {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !searchPaths.contains(trimmed) else { return }
        await mutatePaths { $0.searchPaths.append(trimmed) }
    }

    func removeSearchPath(_ path: String) async {
        await mutatePaths { $0.searchPaths.removeAll { $0 == path } }
    }

    func addIgnorePath(_ path: String) async {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !ignorePaths.contains(trimmed) else { return }
        await mutatePaths { $0.ignorePaths.append(trimmed) }
    }

    func removeIgnorePath(_ path: String) async {
        await mutatePaths { $0.ignorePaths.removeAll { $0 == path } }
    }

    /// Saves one paths mutation under the core's exclusive lock, then reloads the
    /// lists from the saved config, so the pane shows what the disk holds.
    private func mutatePaths(_ body: @escaping @Sendable (inout Config) -> Void) async {
        pathsSaving = true
        defer { pathsSaving = false }
        let store = CoreStore(directory: CoreStore.dataDirectory())
        do {
            try await Task.detached(priority: .utility) { try store.updateConfig(body) }.value
            pathsError = nil
        } catch {
            pathsError = error.localizedDescription
        }
        await reloadPaths()
    }
}
