import SwiftUI

/// The tone a state card takes: the card hairline for a state that is empty or
/// in progress, and the system red the design reserves for failures.
enum StateCardTone {
    case empty
    case inProgress
    case failure
}

/// A state card: an eyebrow, a headline, a body, and an optional action or
/// details, on the content background edged with a hairline in the state's tone.
struct StateCard: View {
    var eyebrow: String?
    var headline: String
    var detail: String
    var tone: StateCardTone
    var identifier: String?
    var textSpacing: CGFloat
    var showsActionSpacer: Bool
    var footer: AnyView?

    init<Footer: View>(
        eyebrow: String? = nil,
        headline: String,
        detail: String,
        tone: StateCardTone = .inProgress,
        identifier: String,
        @ViewBuilder footer: () -> Footer
    ) {
        self.eyebrow = eyebrow
        self.headline = headline
        self.detail = detail
        self.tone = tone
        self.identifier = identifier
        self.textSpacing = 4
        self.showsActionSpacer = false
        self.footer = AnyView(footer())
    }

    /// A state card with no footer.
    init(
        eyebrow: String? = nil,
        headline: String,
        detail: String,
        tone: StateCardTone = .inProgress,
        identifier: String
    ) {
        self.eyebrow = eyebrow
        self.headline = headline
        self.detail = detail
        self.tone = tone
        self.identifier = identifier
        self.textSpacing = 4
        self.showsActionSpacer = false
        self.footer = nil
    }

    /// The card a pane shows for an empty list or a failed action: the eyebrow
    /// naming the state, the headline, a sentence of explanation, and one action
    /// that leaves the state.
    init(
        tone: StateCardTone,
        eyebrow: String,
        title: String,
        message: String,
        actionTitle: String,
        actionIdentifier: String,
        action: @escaping () -> Void
    ) {
        self.eyebrow = eyebrow
        self.headline = title
        self.detail = message
        self.tone = tone
        self.identifier = nil
        self.textSpacing = 12
        self.showsActionSpacer = true
        self.footer = AnyView(
            Button(actionTitle, action: action)
                .buttonStyle(.borderedProminent)
                .tint(DashboardSidebar.accent)
                .controlSize(.small)
                .accessibilityIdentifier(actionIdentifier)
        )
    }

    @ViewBuilder
    var body: some View {
        if let identifier {
            card
                .accessibilityIdentifier(identifier)
        } else {
            card
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: textSpacing) {
                if let eyebrow {
                    Text(eyebrow)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Text(headline)
                    .font(.system(size: 17, weight: .bold))
                    .stateAccessibilityIdentifier(identifier, suffix: "headline")
                Text(detail)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .stateAccessibilityIdentifier(identifier, suffix: "body")
            }
            if showsActionSpacer {
                Spacer(minLength: 0)
            }
            if let footer {
                footer
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(border, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }

    private var border: Color {
        switch tone {
        case .empty, .inProgress: Color(nsColor: .separatorColor)
        case .failure: Color(nsColor: .systemRed)
        }
    }
}

private extension View {
    @ViewBuilder
    func stateAccessibilityIdentifier(_ identifier: String?, suffix: String) -> some View {
        if let identifier {
            accessibilityIdentifier("\(identifier).\(suffix)")
        } else {
            self
        }
    }
}
