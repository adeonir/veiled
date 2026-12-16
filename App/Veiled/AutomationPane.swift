import SwiftUI

/// The automation pane: turning the daily scan on and off and the launch-at-login
/// option.
struct AutomationPane: View {
    @Environment(AppState.self) private var state
    private let model = AutomationModel.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                dailyScanCard
                if !state.automation.isActive {
                    StateCard(
                        tone: .empty,
                        eyebrow: "Automation",
                        title: "Daily scan is off",
                        message: "Turn it on to scan automatically every day.",
                        actionTitle: "Turn On",
                        actionIdentifier: "automation.turnOn"
                    ) {
                        Task { await state.setAutomation(true) }
                    }
                    .accessibilityIdentifier("automation.dailyScanOff")
                }
                loginItemCard
                if let error = state.agentError {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("automation.agentError")
                }
                if let error = model.loginItemError {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("automation.loginItemError")
                }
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
                    .font(.system(size: 13, weight: .semibold))
                Text("Running in the background")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("Daily scan", isOn: Binding(
                get: { state.automation.isActive },
                set: { active in Task { await state.setAutomation(active) } }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
            .accessibilityIdentifier("automation.dailyScan")
        }
        .settingsCard()
    }

    private var loginItemCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Launch at login")
                    .font(.system(size: 13, weight: .semibold))
                Text("Show Veiled in the menu bar after restarting")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("Launch at login", isOn: Binding(
                get: { model.loginItemActive },
                set: { active in Task { await model.setLoginItem(active) } }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
            .accessibilityIdentifier("automation.loginItem")
        }
        .settingsCard()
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
                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
            )
    }
}
