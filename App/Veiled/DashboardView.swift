import SwiftUI

/// The dashboard window: the settings window the design draws, with the sidebar's
/// brand and five panes, and one pane at a time in the content area.
struct DashboardView: View {
    @Environment(AppState.self) private var state
    @State private var pane: DashboardPane = .overview
    @State private var exclusions = ExclusionsModel()

    var body: some View {
        HStack(spacing: 0) {
            DashboardSidebar(selection: $pane)
            content
        }
        .frame(width: 920, height: 570)
        .task {
            await state.load()
        }
        .onAppear {
            state.setDashboardVisible(true)
        }
        .onDisappear {
            state.setDashboardVisible(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard.frame")
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 20) {
            if state.diskAccess == .missing {
                DiskAccessWarning(explanation: "Some folders could not be scanned. Grant access to scan every folder.")
            }
            DashboardContentHeader(pane: pane, exclusions: exclusions)
            paneContent
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(24)
        .frame(width: 734, height: 570, alignment: .topLeading)
    }

    @ViewBuilder
    private var paneContent: some View {
        switch pane {
        case .overview: OverviewView(onManageExclusions: { pane = .exclusions })
        case .exclusions: ExclusionsPane(model: exclusions)
        case .rules: RulesPane()
        case .automation: AutomationPane()
        case .updates: UpdatesSection()
        }
    }
}

/// The content area's header: the pane's title and subtitle, and the Overview's
/// primary preview action and the Exclusions' Add Folder action on the trailing edge. An invalid configuration blocks
/// that action.
private struct DashboardContentHeader: View {
    let pane: DashboardPane
    let exclusions: ExclusionsModel
    @Environment(AppState.self) private var state
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(pane.title)
                    .font(.system(size: 26, weight: .bold))
                    .accessibilityIdentifier("dashboard.title")
                Text(pane.subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if pane == .overview {
                Button("Preview Scan") {
                    openWindow(id: "preview")
                    NSApp.activate(ignoringOtherApps: true)
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!state.overview.configValid)
                .accessibilityIdentifier("overview.previewScan")
            }
            if pane == .exclusions {
                Button {
                    FolderDialog.present { path in
                        Task { await exclusions.add(path) }
                    }
                } label: {
                    Label("Add Folder", systemImage: "plus")
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("exclusions.add")
            }
        }
        .frame(height: 52)
    }
}
