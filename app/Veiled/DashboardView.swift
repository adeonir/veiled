import SwiftUI

/// The dashboard window's first pane, the Overview; the other panes arrive with
/// their own tasks.
struct DashboardView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Dashboard")
                .font(.system(size: 22, weight: .bold))
            if state.diskAccess == .missing {
                DiskAccessWarning()
            }
            OverviewView()
            ScanStatusSection()
            UpdatesSection()
            Divider()
            RulesPane()
            Spacer()
        }
        .padding(24)
        .frame(minWidth: 640, minHeight: 400)
        .task {
            await state.load()
        }
        .onAppear {
            state.setDashboardVisible(true)
        }
        .onDisappear {
            state.setDashboardVisible(false)
        }
        .accessibilityIdentifier("dashboard.frame")
    }
}
