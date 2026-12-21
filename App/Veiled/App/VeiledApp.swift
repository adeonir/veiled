import Foundation
import SwiftUI
import VeiledCore

@main
struct VeiledApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var state = AppState.shared

    var body: some Scene {
        MenuBarExtra {
            PopoverView()
                .environment(state)
        } label: {
            Image(nsImage: VeiledSymbol.menuBarImage)
                .accessibilityLabel("Veiled")
        }
        .menuBarExtraStyle(.window)
        .commands {
            DashboardCommands()
        }

        DashboardWindow(state: state)
    }
}

/// The dashboard window. It waits for the app menu or the popover; the UI test
/// scaffold opens its own window with the same view. The settings window keeps
/// the size the design draws.
@MainActor func DashboardWindow(state: AppState) -> some Scene {
    Window("Dashboard", id: "dashboard") {
        DashboardView()
            .environment(state)
            .background(WindowControlsPosition())
            // The hidden title bar still reserves its height above the content, so
            // the window would add it to the content's height; the view gives it back.
            .padding(.top, -titleBarHeight)
            .onDisappear {
                NSApp.setActivationPolicy(.accessory)
            }
    }
    .windowStyle(.hiddenTitleBar)
    .defaultSize(width: 920, height: 570)
    .windowResizability(.contentSize)
    .defaultLaunchBehavior(.suppressed)
}

/// The height of the title bar of a titled window.
@MainActor private let titleBarHeight = NSWindow.frameRect(
    forContentRect: .zero, styleMask: [.titled, .closable, .miniaturizable]
).height

private struct WindowControlsPosition: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        ControlsPositionView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class ControlsPositionView: NSView {
        private weak var positionedWindow: NSWindow?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, positionedWindow !== window else { return }
            positionedWindow = window
            DispatchQueue.main.async {
                for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                    guard let button = window.standardWindowButton(kind) else { continue }
                    button.setFrameOrigin(NSPoint(x: button.frame.origin.x + 10, y: button.frame.origin.y - 10))
                }
            }
        }
    }
}

/// Opens the dashboard at launch in a UI test, since the menu bar item and the
/// popover are not reachable from the test runner there.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var scaffoldWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        migrateLegacyAgentIfNeeded()
        refreshAgentRegistrationIfNeeded()
        installPathLinkIfNeeded()
        UpdatesModel.shared.start()
        guard ProcessInfo.processInfo.environment["VEILED_UI_TEST"] == "1" else { return }
        NSApp.setActivationPolicy(.regular)
        let window = NSWindow(
            contentRect: NSRect(x: 80, y: 200, width: 920, height: 570),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Dashboard"
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: DashboardView().environment(AppState.shared))
        window.makeKeyAndOrderFront(nil)
        scaffoldWindow = window
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Replaces the legacy CLI LaunchAgent with the app's SMAppService registration.
    /// Tests run with the real account home, so they skip the change.
    private func migrateLegacyAgentIfNeeded() {
        let environment = ProcessInfo.processInfo.environment
        guard environment["VEILED_UI_TEST"] != "1",
              environment["XCTestConfigurationFilePath"] == nil,
              environment["XCTestBundlePath"] == nil
        else { return }
        let outcome = LegacyAgentMigration.migrate()
        if let failure = outcome.failure {
            FileHandle.standardError.write(Data("warning: \(failure)\n".utf8))
        } else if outcome.migrated && outcome.wasActive, let build = Self.bundleBuild {
            UserDefaults.standard.set(build, forKey: AgentLaunchRefresh.lastBuildKey)
        }
    }

    /// Re-registers a registered agent when this launch runs a different bundle
    /// build, so a Sparkle update's new agent plist and executable take effect.
    private func refreshAgentRegistrationIfNeeded() {
        let environment = ProcessInfo.processInfo.environment
        guard environment["VEILED_UI_TEST"] != "1",
              environment["XCTestConfigurationFilePath"] == nil,
              environment["XCTestBundlePath"] == nil
        else { return }
        let defaults = UserDefaults.standard
        let outcome = AgentLaunchRefresh.refresh(
            lastBuild: defaults.string(forKey: AgentLaunchRefresh.lastBuildKey),
            currentBuild: Self.bundleBuild,
            pendingRefresh: defaults.bool(forKey: AgentLaunchRefresh.pendingRefreshKey)
        )
        defaults.set(outcome.pendingRefresh, forKey: AgentLaunchRefresh.pendingRefreshKey)
        if let failure = outcome.failure {
            FileHandle.standardError.write(Data("warning: \(failure)\n".utf8))
        } else if let build = Self.bundleBuild {
            defaults.set(build, forKey: AgentLaunchRefresh.lastBuildKey)
        }
    }

    private static var bundleBuild: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
    }

    /// Creates the direct-download command link unless the person turned it off.
    /// Tests run with the real account settings, so they skip the change.
    private func installPathLinkIfNeeded() {
        let environment = ProcessInfo.processInfo.environment
        guard environment["VEILED_UI_TEST"] != "1",
              environment["XCTestConfigurationFilePath"] == nil,
              environment["XCTestBundlePath"] == nil,
              !UserDefaults.standard.bool(forKey: PathLink.automaticActivationDisabledKey)
        else { return }
        do {
            try PathLink().activate()
        } catch {
            FileHandle.standardError.write(Data("warning: could not install the veiled command: \(error.localizedDescription)\n".utf8))
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

extension OpenWindowAction {
    /// Opens the dashboard and shows the app in the Dock until the window closes.
    @MainActor func dashboard() {
        NSApp.setActivationPolicy(.regular)
        self(id: "dashboard")
        NSApp.activate(ignoringOtherApps: true)
    }
}

struct DashboardCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Open Dashboard") {
                openWindow.dashboard()
            }
        }
    }
}
