import SwiftUI

/// The card a pane shows for an empty list or a failed action: the eyebrow
/// naming the state, the headline, a sentence of explanation, and one action
/// that leaves the state.
struct StateCard: View {
    /// The card's tone: an empty state takes the card hairline, a failure state
    /// the system red the design reserves for failures.
    enum Tone {
        case empty
        case failure
    }

    let tone: Tone
    let eyebrow: String
    let title: String
    let message: String
    let actionTitle: String
    let actionIdentifier: String
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(eyebrow)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.system(size: 17, weight: .bold))
            Text(message)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(actionTitle, action: action)
                .buttonStyle(.borderedProminent)
                .tint(DashboardSidebar.accent)
                .controlSize(.small)
                .accessibilityIdentifier(actionIdentifier)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(
                    tone == .failure ? Color(nsColor: .systemRed) : Color(nsColor: .separatorColor),
                    lineWidth: 1
                )
        )
        .accessibilityElement(children: .contain)
    }
}
