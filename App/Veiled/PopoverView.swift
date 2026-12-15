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
                    VeiledSymbol(size: 18)
                    Text("Veiled")
                        .font(.system(size: 17, weight: .bold))
                }
                Spacer()
                HStack(spacing: 6) {
                    Circle()
                        .fill(state.automation.isActive ? Palette.success : Palette.statusOff)
                        .frame(width: 6, height: 6)
                    Text(state.automation.isActive ? "Daily scan on" : "Daily scan off")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("popover.automation")
            }

            if state.diskAccess == .missing {
                DiskAccessWarning(explanation: "Allow access to complete the scan.", popover: true)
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
                    .frame(height: 28)
                    .background(Color.primary.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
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
