import SwiftUI

/// The automation pane: turning the daily scan on and off and the launch-at-login
/// option.
struct AutomationPane: View {
    @Environment(AppState.self) private var state
    private let model = AutomationModel.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                dailyScanCard
                loginItemCard
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("automation.pane")
        .task {
            await model.loadIfNeeded()
        }
    }

    private var dailyScanCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Daily scan")
                    .font(.system(size: 13, weight: .bold))
                if let error = state.agentError {
                    FailureLines(message: error, identifier: "automation.agentError")
                } else {
                    Text(state.automation.isActive
                        ? "Running in the background"
                        : "Turn it on to scan automatically every day.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Toggle("Daily scan", isOn: Binding(
                get: { state.automation.isActive },
                set: { active in Task { await state.setAutomation(active) } }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .labelsHidden()
            .accessibilityIdentifier("automation.dailyScan")
        }
        .settingsCard()
    }

    private var loginItemCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Launch at login")
                    .font(.system(size: 13, weight: .bold))
                if let error = model.loginItemError {
                    FailureLines(message: error, identifier: "automation.loginItemError")
                } else {
                    Text("Show Veiled in the menu bar after restarting")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Toggle("Launch at login", isOn: Binding(
                get: { model.loginItemActive },
                set: { active in Task { await model.setLoginItem(active) } }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .labelsHidden()
            .accessibilityIdentifier("automation.loginItem")
        }
        .settingsCard()
    }
}

/// A toggle that failed: what failed in bold red, and what to do next.
private struct FailureLines: View {
    let message: String
    let identifier: String

    var body: some View {
        Text(message)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Palette.statusOff)
            .accessibilityIdentifier(identifier)
        Text("Allow Veiled in Login Items and try again.")
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
    }
}

extension View {
    /// The settings card the design tokens define: content background, a hairline
    /// border, and rounded corners on the window background.
    func settingsCard() -> some View {
        self
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Palette.border, lineWidth: 1)
            )
    }
}
