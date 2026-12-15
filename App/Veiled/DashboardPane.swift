import SwiftUI

/// The dashboard's five panes, in the sidebar's order, with the title and subtitle
/// the content area's header shows for each one.
enum DashboardPane: String, CaseIterable, Identifiable {
    case overview
    case exclusions
    case rules
    case automation
    case updates

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .exclusions: "Exclusions"
        case .rules: "Rules"
        case .automation: "Automation"
        case .updates: "Updates"
        }
    }

    var subtitle: String {
        switch self {
        case .overview: "Time Machine exclusions"
        case .exclusions: "Manage the folders kept out of Time Machine."
        case .rules: "Define which folders the scan finds."
        case .automation: "Configure the daily scan and where it looks."
        case .updates: "Manage the installed version of Veiled."
        }
    }

    /// The SF Symbol the sidebar row carries, as the design source names it.
    var symbol: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .exclusions: "folder"
        case .rules: "slider.horizontal.3"
        case .automation: "clock"
        case .updates: "arrow.down.circle"
        }
    }
}
