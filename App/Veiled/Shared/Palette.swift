import AppKit
import SwiftUI

enum Palette {
    static let primary = hex(0x8060CD)
    static let primaryPressed = hex(0x6949B0)
    static let selection = hex(0xA78BFA)
    static let accentSoft = hex(0xA78BFA)

    static let success = dynamic(light: 0x188A50, dark: 0x5FD49A)
    static let statusOff = dynamic(light: 0xD70015, dark: 0xFF6961)
    static let successTint = dynamic(light: 0xDDF1E7, dark: 0x203B33)
    static let onSuccessTint = dynamic(light: 0x246E53, dark: 0x68D4A3)

    static let neutralTint = hex(0x6F6A80).opacity(0.16)
    static let errorTint = Color(nsColor: .systemRed).opacity(0.16)
    static let onErrorTint = dynamic(light: 0xB3261E, dark: 0xFF8A80)
    static let failureTint = dynamic(light: 0xF9E0DE, dark: 0x4A0A08).opacity(0.6)

    static let groupFill = Color(nsColor: NSColor(name: nil) { appearance in
        isDark(appearance) ? NSColor(white: 1, alpha: 0.05) : NSColor(white: 0, alpha: 0.04)
    })

    static let content = Color(nsColor: contentColor)
    static let contentColor = NSColor(name: nil) { appearance in
        isDark(appearance) ? color(0x1E1E1E) : color(0xFFFFFF)
    }
    static let border = Color(nsColor: borderColor)
    static let borderColor = NSColor(name: nil) { appearance in
        isDark(appearance) ? NSColor(white: 1, alpha: 0.1) : NSColor(white: 0, alpha: 0.1)
    }
    static let separatorStrong = dynamic(light: 0xD2D2D6, dark: 0x48484C)
    static let focusRingColor = color(0x8060CD).withAlphaComponent(0.5)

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
