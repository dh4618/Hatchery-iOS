import SwiftUI
import HatcheryStore

/// Collecting a quest reward earns stars, and each flies from the Collect button to the
/// counter so you can see where it went; a bought egg flies the same way from the store
/// down to the Pet tab. Nothing about a flight is stored; it is gone when it lands.
///
/// Thrown, not dragged: it travels the straight line between the two points in whole-
/// point hops, while a rise and fall bends that line into an arc, and it pops on launch
/// and blinks out on arrival — the prototype's three motions, on one clock.
struct StarFlightLayer: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            if !model.flights.isEmpty {
                TimelineView(.animation) { context in
                    ZStack(alignment: .topLeading) {
                        ForEach(model.flights) { flight in
                            star(flight, at: context.date.timeIntervalSince(flight.start), origin: origin)
                        }
                    }
                }
            }
        }
    }

    private func star(_ f: StarFlight, at e: TimeInterval, origin: CGPoint) -> some View {
        let p = max(0, e / StarFlight.duration)
        // Travel: stepped over the first 92%, then sitting on the counter.
        let q = min(1, p / 0.92)
        let travel = p >= 0.92 ? 1 : (q * Double(f.steps)).rounded(.down) / Double(f.steps)
        // Arc: sixteen held heights, a parabola peaking at 46%, down again by 92%.
        let k = min(16, Int(p / 0.0575))
        let fall = k <= 8 ? 1 - pow(1 - Double(k) / 8, 2) : 1 - pow(Double(k - 8) / 8, 2)
        let rise = k >= 16 ? 0 : fall
        let x = f.from.x + (f.to.x - f.from.x) * travel - origin.x
        let y = f.from.y + (f.to.y - f.from.y) * travel - f.lift * rise - origin.y
        return ZStack(alignment: .topTrailing) {
            if f.egg {
                PixelView(sprite: Sprites.mysteryEgg, size: 36)
            } else {
                PixelView(sprite: Sprites.star, size: 27)
                PixelView(sprite: Sprites.plusOne, size: 21)
                    .offset(x: 18, y: -12)
            }
        }
        // An egg can't make the system's tab bar bounce, so it squashes itself as it lands.
        .scaleEffect(p < 0.10 ? 0.667 : (f.egg && p >= 0.92 ? 1.25 : 1))
        .opacity(p < 0.97 ? 1 : 0)
        .position(x: x, y: y)
    }
}
