import Foundation
import Observation

@MainActor
@Observable
final class AutomationModel {
    static let shared = AutomationModel()

    private(set) var loginItemActive = false
    private(set) var loginItemError: String?

    private let loginItem: any LoginItemControlling
    private var loaded = false

    init(loginItem: (any LoginItemControlling)? = nil) {
        self.loginItem = loginItem ?? Self.makeLoginItem()
    }

    static func makeLoginItem(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> any LoginItemControlling {
        environment["VEILED_UI_TEST"] == "1" ? StubLoginItem() : LiveLoginItem()
    }

    func loadIfNeeded() async {
        guard !loaded else { return }
        loaded = true
        loginItemActive = await loginItem.isRegistered()
    }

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
