import SwiftUI

/// The dashboard window: the Overview pane, and the management panes.
struct DashboardView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        ScrollView {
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
                Divider()
                AutomationPane()
                Divider()
                ExclusionsPane()
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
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
