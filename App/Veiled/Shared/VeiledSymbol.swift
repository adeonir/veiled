import AppKit
import SwiftUI

/// The Veiled symbol: the rounded square outline with five diagonal stripes,
/// drawn from the design source's path geometry so the mark scales as one drawing.
struct VeiledSymbol: View {
    var size: CGFloat = 18

    /// The menu bar icon: the same drawing in one colour as a template image, so
    /// the system paints it for the light and dark menu bar.
    static let menuBarImage: NSImage = makeMenuBarImage()

    var body: some View {
        ZStack {
            VeiledSymbolStripes()
                .fill(Self.stripe)
                .clipShape(RoundedRectangle(cornerRadius: size * Geometry.cornerRadius))
            RoundedRectangle(cornerRadius: size * Geometry.cornerRadius)
                .strokeBorder(Self.outline, lineWidth: size * Geometry.outlineWidth)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// The design source's 18pt box: the corner radius, the outline width, and the
    /// five stripes' vertices, in box points so the mark scales as one drawing.
    enum Geometry {
        static let side: CGFloat = 18
        static let cornerRadius: CGFloat = 4.90909 / 18
        static let outlineWidth: CGFloat = 1.6363636 / 18
        static let stripes: [[CGPoint]] = [
            [CGPoint(x: 0, y: 0), CGPoint(x: 3.47175, y: 0), CGPoint(x: 0, y: 3.47175)],
            [
                CGPoint(x: 0, y: 6.942375), CGPoint(x: 6.942375, y: 0),
                CGPoint(x: 10.414125, y: 0), CGPoint(x: 0, y: 10.414125),
            ],
            [
                CGPoint(x: 0, y: 13.88475), CGPoint(x: 13.88475, y: 0),
                CGPoint(x: 17.3565, y: 0), CGPoint(x: 0, y: 17.3565),
            ],
            [
                CGPoint(x: 2.827125, y: 18), CGPoint(x: 18, y: 2.827125),
                CGPoint(x: 18, y: 6.298875), CGPoint(x: 6.298875, y: 18),
            ],
            [
                CGPoint(x: 9.7695, y: 18), CGPoint(x: 18, y: 9.7695),
                CGPoint(x: 18, y: 13.24125), CGPoint(x: 13.24125, y: 18),
            ],
        ]
    }

    /// The outline takes the design system's primary violet; the stripes keep the
    /// design source's deeper accent, which the system has no token for.
    private static let outline = Color(red: 0x80 / 255, green: 0x60 / 255, blue: 0xCD / 255)
    private static let stripe = Color(red: 0x80 / 255, green: 0x60 / 255, blue: 0xCD / 255)

    private static func makeMenuBarImage(size: CGFloat = 16) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
            let scale = rect.width / Geometry.side
            let radius = rect.width * Geometry.cornerRadius
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).addClip()
            NSColor.black.setFill()
            for stripe in Geometry.stripes {
                guard let first = stripe.first else { continue }
                let path = NSBezierPath()
                path.move(to: NSPoint(x: first.x * scale, y: first.y * scale))
                for point in stripe.dropFirst() {
                    path.line(to: NSPoint(x: point.x * scale, y: point.y * scale))
                }
                path.close()
                path.fill()
            }
            NSGraphicsContext.restoreGraphicsState()

            let lineWidth = rect.width * Geometry.outlineWidth
            let inset = lineWidth / 2
            let border = NSBezierPath(
                roundedRect: rect.insetBy(dx: inset, dy: inset),
                xRadius: radius - inset,
                yRadius: radius - inset
            )
            border.lineWidth = lineWidth
            border.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
}

/// The five stripes of the symbol, as one path of closed bands.
private struct VeiledSymbolStripes: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = rect.width / VeiledSymbol.Geometry.side
        var path = Path()
        for stripe in VeiledSymbol.Geometry.stripes {
            guard let first = stripe.first else { continue }
            path.move(to: CGPoint(x: first.x * scale, y: first.y * scale))
            for point in stripe.dropFirst() {
                path.addLine(to: CGPoint(x: point.x * scale, y: point.y * scale))
            }
            path.closeSubpath()
        }
        return path
    }
}
