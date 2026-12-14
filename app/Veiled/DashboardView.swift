import SwiftUI

/// The dashboard window's skeleton: the scan status until the panes arrive.
struct DashboardView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Dashboard")
                .font(.system(size: 22, weight: .bold))
            if state.diskAccess == .missing {
                DiskAccessWarning()
            }
            ScanStatusSection()
            UpdatesSection()
            Divider()
            RulesPane()
            Spacer()
        }
        .padding(24)
        .frame(minWidth: 640, minHeight: 400)
        .task {
            await state.loadIfNeeded()
        }
        .accessibilityIdentifier("dashboard.frame")
    }
}
