import SwiftUI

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

        Window("Scan Preview", id: "preview") {
            PreviewView()
                .environment(state)
        }
        .defaultLaunchBehavior(.suppressed)
    }
}

/// The dashboard window. It waits for the app menu or the popover; the UI test
/// scaffold opens its own window with the same view. The settings window keeps
/// the size the design draws.
func DashboardWindow(state: AppState) -> some Scene {
    WindowGroup("Dashboard", id: "dashboard") {
        DashboardView()
            .environment(state)
    }
    .defaultSize(width: 920, height: 570)
    .windowResizability(.contentSize)
    .defaultLaunchBehavior(.suppressed)
}

/// Opens the dashboard at launch in a UI test, since the menu bar item and the
/// popover are not reachable from the test runner there.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var scaffoldWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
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

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

struct DashboardCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Open Dashboard") {
                openWindow(id: "dashboard")
                NSApp.activate(ignoringOtherApps: true)
            }
        }
    }
}
