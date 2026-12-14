import SwiftUI

/// The dashboard window's skeleton: the scan status until the panes arrive.
struct DashboardView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Dashboard")
                    .font(.system(size: 22, weight: .bold))
                ScanStatusSection()
                AutomationPane()
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minWidth: 640, minHeight: 400)
        .task {
            await state.loadIfNeeded()
        }
        .accessibilityIdentifier("dashboard.frame")
    }
}
