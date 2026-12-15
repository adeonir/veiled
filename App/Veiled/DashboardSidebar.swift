import AppKit
import SwiftUI

/// The dashboard's sidebar: the Veiled brand and symbol above the five pane rows,
/// with the selected row marked by the system's veil tint.
struct DashboardSidebar: View {
    @Binding var selection: DashboardPane

    /// The primary violet the selected row's symbol and the primary actions take.
    static let accent = Color(red: 0xA7 / 255, green: 0x8B / 255, blue: 0xFA / 255)

    /// The sidebar column, one step darker than the window in both appearances.
    private static let background = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0x28 / 255, green: 0x28 / 255, blue: 0x28 / 255, alpha: 1)
            : NSColor(srgbRed: 0xE3 / 255, green: 0xE3 / 255, blue: 0xE3 / 255, alpha: 1)
    })

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            brand
            VStack(spacing: 4) {
                ForEach(DashboardPane.allCases) { pane in
                    row(pane)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(width: 186, alignment: .topLeading)
        .frame(maxHeight: .infinity)
        .background(Self.background)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sidebar.frame")
    }

    private var brand: some View {
        HStack(spacing: 8) {
            VeiledSymbol(size: 18)
            Text("Veiled")
                .font(.system(size: 17, weight: .bold))
        }
        .frame(width: 154, height: 42, alignment: .leading)
    }

    private func row(_ pane: DashboardPane) -> some View {
        let selected = selection == pane
        return Button {
            selection = pane
        } label: {
            HStack(spacing: 8) {
                Image(systemName: pane.symbol)
                    .font(.system(size: 13))
                    .foregroundStyle(selected ? Self.accent : Color.secondary)
                    .frame(width: 16, height: 16)
                Text(pane.title)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(width: 154, height: 34)
            .background(
                selected ? Self.accent.opacity(0.16) : Color.clear,
                in: RoundedRectangle(cornerRadius: 6)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("sidebar.item.\(pane.rawValue)")
    }
}
