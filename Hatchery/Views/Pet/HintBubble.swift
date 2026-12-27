import SwiftUI
import HatcheryStore

/// The greyed-out pet whose hint is showing, and when a greyed-out pet was last tapped: a tap
/// anywhere closes the hint, unless it was a tap on another of them, which has just moved it.
struct Peek: Equatable {
    var unmet: Achievements.Unmet?
    var tapped = Date.distantPast

    /// Shows this one's hint, or closes it if it is the one showing.
    mutating func tap(_ next: Achievements.Unmet) {
        unmet = unmet?.species == next.species ? nil : next
        tapped = Date()
    }

    /// The scroll view the collection is in, which the bubble must fit inside.
    static let space = "petPage"
    /// How long a hint shows, if nothing closes it sooner.
    static let shown: Double = 4
}

/// Where the card of the pet in `Peek` is.
struct PeekedCard: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// What it would take to meet a pet, said over its card like a speech bubble: in the Undo bar's
/// colours, with a sprite's corners, a tail pointing at the card. Fills the grid it lies over.
struct HintBubble: View {
    let text: String
    /// The card, and the top of what can be seen, both in the grid's own space.
    let card: CGRect
    let top: CGFloat
    let close: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        BubblePlace(card: card, top: top) {
            Text(text)
                .font(palette.ui(14))
                .foregroundStyle(palette.bg)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(palette.ink, in: PixelBlock())
                .contentShape(Rectangle())
                .onTapGesture(perform: close)
            BubbleTail()
                .fill(palette.ink)
                .frame(width: BubbleTail.side, height: BubbleTail.side)
                .allowsHitTesting(false)
        }
        // The card itself says it, to VoiceOver.
        .accessibilityHidden(true)
    }
}

/// The bubble over the middle of the card, kept within the grid's sides; under the card when
/// there is no space above it. The tail is centred on the edge they share, half behind the
/// bubble, so it points either way.
private struct BubblePlace: Layout {
    let card: CGRect
    let top: CGFloat
    private let widest: CGFloat = 230
    private let gap: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let size = subviews[0].sizeThatFits(ProposedViewSize(width: min(widest, bounds.width), height: nil))
        let left = max(0, min(card.midX - size.width / 2, bounds.width - size.width))
        let above = card.minY - gap - size.height >= top + 4
        let y = above ? card.minY - gap - size.height : card.maxY + gap
        let edge = above ? card.minY - gap : card.maxY + gap
        subviews[0].place(at: CGPoint(x: bounds.minX + left, y: bounds.minY + y), anchor: .topLeading, proposal: ProposedViewSize(size))
        subviews[1].place(at: CGPoint(x: bounds.minX + card.midX, y: bounds.minY + edge), anchor: .center, proposal: .unspecified)
    }
}

/// A filled block with a sprite's corners: one 2pt pixel missing from each.
private struct PixelBlock: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.addRect(CGRect(x: r.minX + 2, y: r.minY, width: r.width - 4, height: 2))
        p.addRect(CGRect(x: r.minX, y: r.minY + 2, width: r.width, height: r.height - 4))
        p.addRect(CGRect(x: r.minX + 2, y: r.maxY - 2, width: r.width - 4, height: 2))
        return p
    }
}

/// A diamond in 2pt pixels.
private struct BubbleTail: Shape {
    static let side: CGFloat = 14
    func path(in r: CGRect) -> Path {
        var p = Path()
        for (row, width) in [CGFloat(2), 6, 10, 14, 10, 6, 2].enumerated() {
            p.addRect(CGRect(x: r.midX - width / 2, y: r.minY + CGFloat(row) * 2, width: width, height: 2))
        }
        return p
    }
}
