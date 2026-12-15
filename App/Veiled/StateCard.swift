import SwiftUI

/// The tone a state card takes: the separator hairline for a state in progress,
/// and the system red for a state that failed.
enum StateCardTone {
    case inProgress
    case failure
}

/// A state card: an eyebrow, a headline, a body, and an optional action and
/// details, on the content background edged with a hairline in the state's tone.
struct StateCard<Footer: View>: View {
    var eyebrow: String?
    var headline: String
    var detail: String
    var tone: StateCardTone = .inProgress
    var identifier: String
    @ViewBuilder var footer: () -> Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                if let eyebrow {
                    Text(eyebrow)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Text(headline)
                    .font(.system(size: 17, weight: .bold))
                    .accessibilityIdentifier("\(identifier).headline")
                Text(detail)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("\(identifier).body")
            }
            footer()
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
        .accessibilityIdentifier(identifier)
    }

    private var border: Color {
        switch tone {
        case .inProgress: Color(nsColor: .separatorColor)
        case .failure: .red
        }
    }
}

extension StateCard where Footer == EmptyView {
    /// A state card with no action.
    init(eyebrow: String? = nil, headline: String, detail: String, tone: StateCardTone = .inProgress, identifier: String) {
        self.init(eyebrow: eyebrow, headline: headline, detail: detail, tone: tone, identifier: identifier) {
            EmptyView()
        }
    }
}
