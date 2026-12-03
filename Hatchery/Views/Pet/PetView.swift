import SwiftUI
import HatcheryStore

// A creature, drawn and alive: blinking on its own rhythm, bobbing on the spot, and —
// when you pet it — pleased about it, with a heart. Every timing is the prototype's, and
// every one comes off the creature's id-derived seed, so a roomful is never in step and
// nobody changes gait between redraws.
//
// Everything is stepped: a sprite that glides between positions would give away that it
// is a drawing laid over a page rather than a thing that lives there.

enum PetMotion {
    /// How long petting lasts: the happy face, and the hop or the shake inside it.
    static let petted: TimeInterval = 1.3

    static func seconds(_ seed: UInt32, _ index: Int, mod: UInt32) -> Double {
        Double(Seeds.at(seed, index) % mod) / 10
    }

    /// Where a cycle of `duration`, started `delay` seconds before the clock's zero, is at.
    static func phase(_ t: TimeInterval, duration: Double, delay: Double) -> Double {
        let x = (t + delay).truncatingRemainder(dividingBy: duration)
        return (x < 0 ? x + duration : x) / duration
    }

    /// The blink: the second frame, uncovered for a moment every few seconds.
    static func blinking(_ seed: UInt32, at t: TimeInterval) -> Bool {
        let p = phase(t, duration: 4 + seconds(seed, 6, mod: 41), delay: seconds(seed, 7, mod: 80))
        return p >= 0.96 && p < 0.99
    }

    /// The idle bob: up one sprite pixel for a fifth of every 1.6 seconds.
    static func bob(_ seed: UInt32, at t: TimeInterval) -> CGFloat {
        let p = phase(t, duration: 1.6, delay: seconds(seed, 8, mod: 16))
        return p >= 0.55 && p < 0.75 ? -1 : 0
    }

    /// A pet that floats (Sprites.floating) hovers instead of bobbing: 0, up one, up two, up
    /// one, a step every 0.4 seconds. It is drawn above the floor already, and never hops.
    static func hover(_ seed: UInt32, at t: TimeInterval) -> CGFloat {
        let steps: [CGFloat] = [0, -1, -2, -1]
        return steps[min(3, Int(phase(t, duration: 1.6, delay: seconds(seed, 8, mod: 16)) * 4))]
    }

    /// Two hops over 0.8 seconds, in sprite pixels.
    static func hop(_ elapsed: TimeInterval) -> CGFloat {
        let p = elapsed / 0.8
        return (p >= 0.15 && p < 0.30) || (p >= 0.45 && p < 0.60) ? -2 : 0
    }

    /// An egg has no legs: it shakes, a pixel each way, for 0.6 seconds.
    static func shake(_ elapsed: TimeInterval) -> CGFloat {
        let p = elapsed / 0.6
        let marks: [(Double, CGFloat)] = [(0.12, -1), (0.25, 1), (0.37, -1), (0.50, 1), (0.62, -1), (0.75, 1), (0.87, 0)]
        var x: CGFloat = 0
        for (at, value) in marks where p >= at { x = value }
        return p >= 1 ? 0 : x
    }

    /// Asleep: up one sprite pixel for the second half of every 2.5 seconds — breathing.
    static func breathe(_ seed: UInt32, at t: TimeInterval) -> CGFloat {
        phase(t, duration: 2.5, delay: seconds(seed, 8, mod: 16)) >= 0.5 ? -1 : 0
    }

    /// The zzz of a pet asleep (art/effects/zzz.png): four 16x16 frames side by side, half a
    /// second each; its top-left one right of the head's centre and fourteen above the top
    /// of the head, from the same anchor as the heart. Reduced motion holds frame 2.
    static let zzz = (frame: 16, frames: 4, seconds: 0.5, dx: 1, dy: -14, still: 2)
    static func zzzFrame(at t: TimeInterval) -> Int { Int(t / zzz.seconds) % zzz.frames }

    /// The heart's rise over 1.1 seconds, in sprite pixels, and whether it is still showing.
    static func heart(_ elapsed: TimeInterval) -> (rise: CGFloat, visible: Bool) {
        let p = elapsed / 1.1
        if p >= 1 { return (-4, false) }
        return (-CGFloat(min(4, Int(p / 0.2))), true)
    }
}

/// A pet at one moment. `size` is its whole 24-pixel canvas, in points.
struct PetView: View {
    let sprite: Sprite
    let size: CGFloat
    let seed: UInt32
    var isEgg = false
    /// Hovers rather than bobs, and is not hopped when petted.
    var floats = false
    /// When it was last petted, while the reaction lasts.
    var pettedAt: Date?
    /// Asleep: its blink frame and nothing else, breathing, with the zzz; never petted.
    var asleep = false
    let now: Date
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let u = size / CGFloat(sprite.w)
        let t = now.timeIntervalSinceReferenceDate
        let elapsed = asleep ? nil : pettedAt.map { now.timeIntervalSince($0) }
        let happy = elapsed != nil
        let frame: Frame = asleep ? (sprite.hasAltFrame ? .alt : .still)
            : happy && !isEgg && sprite.happy != nil ? .happy
            : !happy && !reduceMotion && sprite.hasAltFrame && PetMotion.blinking(seed, at: t) ? .alt
            : .still
        let dx: CGFloat = reduceMotion ? 0 : happy && isEgg ? PetMotion.shake(elapsed ?? 0) : 0
        let hovers = floats && !isEgg
        let dy: CGFloat = reduceMotion ? 0
            : asleep ? PetMotion.breathe(seed, at: t)
            : hovers ? PetMotion.hover(seed, at: t)
            : happy ? (isEgg ? 0 : PetMotion.hop(elapsed ?? 0)) : PetMotion.bob(seed, at: t)
        let heart = reduceMotion ? (rise: CGFloat(0), visible: happy) : PetMotion.heart(elapsed ?? 0)
        let head = Sprites.headAnchor(sprite)

        ZStack(alignment: .topLeading) {
            PixelView(sprite: sprite, size: size, fit: .canvas, frame: frame)
                .offset(x: dx * u, y: dy * u)
            // Outside what breathes, so it stays put: one 16x16 frame of the four, shown
            // through a window its own size.
            if asleep {
                let z = PetMotion.zzz
                let shown = reduceMotion ? z.still : PetMotion.zzzFrame(at: t)
                ArtView(name: "zzz", w: z.frame * z.frames, h: z.frame, scale: u)
                    .offset(x: -CGFloat(shown * z.frame) * u)
                    .frame(width: CGFloat(z.frame) * u, height: CGFloat(z.frame) * u, alignment: .topLeading)
                    .clipped()
                    .offset(x: CGFloat(head.x + z.dx) * u, y: CGFloat(head.y + z.dy) * u)
            }
            // Outside what hops, so it rises straight up rather than hopping along.
            if happy && heart.visible {
                ArtView(name: "heart", w: 7, h: 6, scale: u)
                    .offset(x: CGFloat(head.x - 3) * u, y: (CGFloat(head.y - 8) + heart.rise) * u)
            }
        }
        .frame(width: size, height: size * CGFloat(sprite.h) / CGFloat(sprite.w), alignment: .topLeading)
    }
}

/// A pet on its own clock, for anywhere that is not the room.
struct LivePet: View {
    let sprite: Sprite
    let size: CGFloat
    let seed: UInt32
    var isEgg = false
    var floats = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: reduceMotion ? 60 : 1.0 / 20)) { context in
            PetView(sprite: sprite, size: size, seed: seed, isEgg: isEgg, floats: floats, now: context.date)
        }
    }
}
