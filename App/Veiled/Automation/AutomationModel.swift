import Foundation
import Observation

/// The automation pane's own state: the login item. The daily agent's state
/// lives in `AppState`, because the popover shows it too.
@MainActor
@Observable
final class AutomationModel {
    static let shared = AutomationModel()

    private(set) var loginItemActive = false
    /// The failure of the last launch-at-login toggle.
    private(set) var loginItemError: String?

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
}
