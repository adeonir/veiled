import SwiftUI

/// The dashboard window: the settings window the design draws, with the sidebar's
/// brand and six panes, and one pane at a time in the content area.
struct DashboardView: View {
    @Environment(AppState.self) private var state
    @State private var pane: DashboardPane = .overview
    @State private var rulesModel = RulesModel()
    @State private var exclusions = ExclusionsModel()
    @State private var scanning = false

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
            DashboardContentHeader(
                pane: pane,
                rulesModel: rulesModel,
                exclusions: exclusions,
                onPreviewScan: { scanning = true }
            )
            if state.diskAccess == .missing {
                DiskAccessWarning(explanation: "Some folders could not be scanned. Grant access to scan every folder.")
            }
            paneContent
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(24)
        .frame(width: 734, height: 570, alignment: .topLeading)
        .background(Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(srgbRed: 50 / 255, green: 50 / 255, blue: 50 / 255, alpha: 1)
                : NSColor(srgbRed: 236 / 255, green: 236 / 255, blue: 236 / 255, alpha: 1)
        }))
        .sheet(isPresented: $scanning) {
            ScanSheet(onClose: { scanning = false })
        }
    }

    @ViewBuilder
    private var paneContent: some View {
        switch pane {
        case .overview: OverviewView()
        case .exclusions: ExclusionsPane(model: exclusions)
        case .scanLocations: ScanLocationsPane()
        case .rules: RulesPane(model: rulesModel)
        case .automation: AutomationPane()
        case .updates: UpdatesSection()
        }
    }
}

/// The content area's header: the pane's title and subtitle, and the pane's
/// primary action on the trailing edge: Preview Scan on the Overview, Add Folder on
/// Exclusions, New Rule on Rules. An invalid configuration blocks the Overview's action.
private struct DashboardContentHeader: View {
    let pane: DashboardPane
    let rulesModel: RulesModel
    let exclusions: ExclusionsModel
    let onPreviewScan: () -> Void
    @Environment(AppState.self) private var state

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(pane.title)
                    .font(.system(size: 26, weight: .bold))
                    .accessibilityIdentifier("dashboard.title")
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("dashboard.subtitle")
            }
            Spacer()
            if pane == .overview {
                Button(action: onPreviewScan) {
                    Label("Preview Scan", systemImage: "eye")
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
            if pane == .rules {
                Button {
                    rulesModel.beginCreation()
                } label: {
                    Label("New Rule", systemImage: "plus")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(rulesModel.isDraftShown || rulesModel.saving)
                .accessibilityIdentifier("rules.new")
            }
        }
        .frame(height: 52)
    }

    /// The pane's subtitle; the Overview reports the scan that was just applied
    /// until the next one starts.
    private var subtitle: String {
        if pane == .overview, let summary = state.justApplied {
            let count = summary.applied + summary.returned
            return "Last scan applied \(count) \(count == 1 ? "change" : "changes") · Just now"
        }
        return pane.subtitle
    }
}
