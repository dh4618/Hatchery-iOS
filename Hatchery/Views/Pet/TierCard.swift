import SwiftUI
import HatcheryStore

// A pet's card dressed for its tier, so a rarer pet looks the part: on the collection card,
// the Feeding card and the hatch card.
//
//   Common     the plain game card, as every other card
//   Rare       a pale blue card with a pixel dot pattern, a blue frame and blue sparkles
//   Legendary  a pale gold card with a diamond pattern, a gold frame and gold sparkles
//
// The Android app draws the same (ui/TierCard.kt), with the same colours.

/// The colours of a tier's card, in one theme.
struct TierLook {
    let background: UInt32
    let pattern: UInt32
    let frame: UInt32
    let sparkle: UInt32

    /// Nil for Common, which keeps the plain card.
    static func of(_ tier: Tier, dark: Bool) -> TierLook? {
        switch (tier, dark) {
        case (.common, _): nil
        case (.rare, false): TierLook(background: 0xEEF1F8, pattern: 0xC9D5EE, frame: 0x9FB4E0, sparkle: 0x9FB4E0)
        case (.rare, true): TierLook(background: 0x313A52, pattern: 0x46557A, frame: 0x8BA3DA, sparkle: 0x8BA3DA)
        case (.legendary, false): TierLook(background: 0xFCF3DE, pattern: 0xF5E2B4, frame: 0xD9A93B, sparkle: 0xE3B23C)
        case (.legendary, true): TierLook(background: 0x3F3A2B, pattern: 0x564C31, frame: 0xE0B347, sparkle: 0xF1C75A)
        }
    }

    /// Where the four sparkles sit, as shares of the card: near the corners, clear of the pet.
    static let sparkles: [(x: CGFloat, y: CGFloat)] = [(0.14, 0.16), (0.78, 0.22), (0.24, 0.74), (0.84, 0.82)]
}

/// The pattern and sparkles behind a Rare or Legendary pet, drawn in whole points so they
/// stay crisp like the sprites.
struct TierBackground: View {
    let tier: Tier
    let look: TierLook

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: look.background)))
            let pattern = GraphicsContext.Shading.color(Color(hex: look.pattern))
            if tier == .legendary {
                // Diamonds on a 12-point grid, every other row shifted by half.
                var row = 0
                for y in stride(from: CGFloat(0), through: size.height + 6, by: 6) {
                    let shift: CGFloat = row % 2 == 0 ? 0 : 6
                    for x in stride(from: shift, through: size.width + 6, by: 12) {
                        var d = Path()
                        d.move(to: CGPoint(x: x, y: y - 3))
                        d.addLine(to: CGPoint(x: x + 3, y: y))
                        d.addLine(to: CGPoint(x: x, y: y + 3))
                        d.addLine(to: CGPoint(x: x - 3, y: y))
                        d.closeSubpath()
                        context.fill(d, with: pattern)
                    }
                    row += 1
                }
            } else {
                // Two-point dots on a 10-point grid.
                for y in stride(from: CGFloat(4), through: size.height, by: 10) {
                    for x in stride(from: CGFloat(4), through: size.width, by: 10) {
                        context.fill(Path(CGRect(x: x, y: y, width: 2, height: 2)), with: pattern)
                    }
                }
            }
            // Pixel sparkles: a plus three points thick and nine across.
            let sparkle = GraphicsContext.Shading.color(Color(hex: look.sparkle))
            for spot in TierLook.sparkles {
                let x = (size.width * spot.x).rounded(), y = (size.height * spot.y).rounded()
                context.fill(Path(CGRect(x: x - 4.5, y: y - 1.5, width: 9, height: 3)), with: sparkle)
                context.fill(Path(CGRect(x: x - 1.5, y: y - 4.5, width: 3, height: 9)), with: sparkle)
            }
        }
        .accessibilityHidden(true)
    }
}

/// `pixelCard`, dressed for a tier. A chosen card keeps the accent frame, so the one on show
/// is still clear among the rare ones.
struct TierCard: ViewModifier {
    let tier: Tier?
    var on = false
    var padding: CGFloat?
    @Environment(\.palette) private var palette

    func body(content: Content) -> some View {
        if let tier, let look = TierLook.of(tier, dark: palette.isDark) {
            content
                .padding(padding ?? 0)
                .background(TierBackground(tier: tier, look: look))
                .overlay(PixelFrame().fill(on ? palette.accent : Color(hex: look.frame)).padding(-2))
                .padding(2)
        } else {
            content.pixelCard(on: on, padding: padding)
        }
    }
}

extension View {
    /// A pet's card: plain for Common, patterned with sparkles for Rare and Legendary.
    func tierCard(_ tier: Tier?, on: Bool = false, padding: CGFloat? = nil) -> some View {
        modifier(TierCard(tier: tier, on: on, padding: padding))
    }
}
