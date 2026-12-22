import AppKit
import SwiftUI

/// The identity colors of the design guide (DESIGN.md), one place for the views.
enum Palette {
    /// The primary violet of filled actions and the selected sidebar icon.
    static let primary = hex(0x8060CD)
    static let primaryPressed = hex(0x6949B0)
    /// The wash behind the selected sidebar row, applied at 16%.
    static let selection = hex(0xA78BFA)
    /// The soft violet of accent icons, such as the drop area arrow.
    static let accentSoft = hex(0xA78BFA)

    /// The on state of the scan status dot and loose success icons.
    static let success = dynamic(light: 0x188A50, dark: 0x5FD49A)
    /// The off state of the scan status dot.
    static let statusOff = dynamic(light: 0xD70015, dark: 0xFF6961)
    static let successTint = dynamic(light: 0xDDF1E7, dark: 0x203B33)
    static let onSuccessTint = dynamic(light: 0x246E53, dark: 0x68D4A3)

    /// The neutral badge wash of an inactive state.
    static let neutralTint = hex(0x6F6A80).opacity(0.16)
    /// The error badge wash and text of an invalid state.
    static let errorTint = Color(nsColor: .systemRed).opacity(0.16)
    static let onErrorTint = dynamic(light: 0xB3261E, dark: 0xFF8A80)
    /// The translucent fill of the failed scan badge, so the popover material shows
    /// through. Dark takes a deep red to keep the light red text readable over it.
    static let failureTint = dynamic(light: 0xF9E0DE, dark: 0x4A0A08).opacity(0.6)

    /// The translucent fill of cards and grouped surfaces: black 4% in Light, white 5% in Dark.
    static let groupFill = Color(nsColor: NSColor(name: nil) { appearance in
        isDark(appearance) ? NSColor(white: 1, alpha: 0.05) : NSColor(white: 0, alpha: 0.04)
    })

    /// The background of fields and tables: white in Light, near black in Dark.
    static let content = Color(nsColor: contentColor)
    static let contentColor = NSColor(name: nil) { appearance in
        isDark(appearance) ? color(0x1E1E1E) : color(0xFFFFFF)
    }
    /// The hairline around fields and tables: black 10% in Light, white 10% in Dark.
    static let border = Color(nsColor: borderColor)
    static let borderColor = NSColor(name: nil) { appearance in
        isDark(appearance) ? NSColor(white: 1, alpha: 0.1) : NSColor(white: 0, alpha: 0.1)
    }
    /// The dashed outline of the drop area.
    static let separatorStrong = dynamic(light: 0xD2D2D6, dark: 0x48484C)
    /// The ring around a focused field: the primary violet at 50%.
    static let focusRingColor = color(0x8060CD).withAlphaComponent(0.5)

    /// The backup meter, from the largest folder to the other folders.
    static let meter: [Color] = [
        hex(0x009B5D), hex(0xFF8531), hex(0x809BCE), hex(0xEB534E), hex(0xEAB308),
    ]
    static let meterOther = hex(0x808080)

    static func hex(_ value: UInt32) -> Color {
        Color(nsColor: color(value))
    }

    private static func color(_ value: UInt32) -> NSColor {
        NSColor(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            isDark(appearance) ? color(dark) : color(light)
        })
    }

    private static func isDark(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }
}

/// The filled primary action: the primary violet, deeper while pressed.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var controlSize

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(height: controlSize == .small ? 24 : 28)
            .background(
                configuration.isPressed ? Palette.primaryPressed : Palette.primary,
                in: RoundedRectangle(cornerRadius: 6)
            )
            .opacity(isEnabled ? 1 : 0.4)
    }
}
