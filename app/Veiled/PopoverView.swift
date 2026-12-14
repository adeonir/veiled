import SwiftUI

/// The menu bar popover: the brand and the automation state, the scan status, the
/// backup impact, and the dashboard action.
struct PopoverView: View {
    @Environment(AppState.self) private var state
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "eye.slash")
                        .foregroundStyle(Color(red: 0xA7 / 255, green: 0x8B / 255, blue: 0xFA / 255))
                        .font(.system(size: 15))
                    Text("Veiled")
                        .font(.system(size: 17, weight: .bold))
                }
                Spacer()
                Text(state.automation.isActive ? "Daily scan on" : "Daily scan off")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("popover.automation")
            }

            if state.diskAccess == .missing {
                Divider()
                DiskAccessWarning()
            }
            Divider()
            ScanStatusSection()
            Divider()
            ImpactView()
            Divider()

            Button {
                openWindow(id: "dashboard")
                NSApp.activate(ignoringOtherApps: true)
            } label: {
                Text("Open Dashboard")
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.regular)
            .accessibilityIdentifier("popover.openDashboard")
        }
        .padding(16)
        .frame(width: 300)
        .task {
            await state.load()
        }
        .onAppear {
            state.setPopoverVisible(true)
        }
        .onDisappear {
            state.setPopoverVisible(false)
        }
        .accessibilityIdentifier("popover.frame")
    }
}
