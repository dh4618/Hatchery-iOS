// Pixel art as data: a palette plus one string per row, where a character indexes the
// palette and "." is transparent, in frames that all share that one palette.
//
// A creature's frames come in named animations, each drawn as a file of its own in
// art/creatures — fox/adult/fox_adult_blink.png — that animations.json lists:
//
//   egg       idle     still
//             wobble   nudged a pixel one way, then the other
//   creature  idle     eyes open — where it stands and where the heart goes are measured on this
//             blink    eyes shut
//             pet      ^^ and a blush, for when you pet it
//
// The creatures are drawn in art/ and turned into Sprites+Creatures.swift by
// scripts/make-sprites.py; the star and the "+1" are small enough to write by hand, in
// Sprites+Glyphs.swift.

public struct Sprite: Hashable, Sendable {
    public var w: Int
    public var h: Int
    /// The column the middle of its head is in, for a lopsided pet (Mocha's handle, say): one
    /// whose head isn't in the middle of what it draws. Nil when it is.
    public var headX: Int?
    /// "#RRGGBB" for creatures. The glyphs use "currentColor": the colour of whatever they
    /// are drawn in, so one star serves every theme.
    public var palette: [String]
    /// Each animation's frames, by name; a frame is one string per row.
    public var animations: [String: [[String]]]

    public init(w: Int, h: Int, headX: Int? = nil, palette: [String], animations: [String: [[String]]]) {
        self.w = w; self.h = h; self.headX = headX; self.palette = palette; self.animations = animations
    }

    /// A single drawing: a glyph.
    public init(w: Int, h: Int, palette: [String], rows: [String]) {
        self.init(w: w, h: h, palette: palette, animations: ["idle": [rows]])
    }

    /// An animation's frames, in order; none for an animation it doesn't have.
    public func frames(_ name: String) -> [[String]] { animations[name] ?? [] }

    /// The still drawing: the idle frame.
    public var rows: [String] { animations["idle"]?.first ?? [] }

    /// The frame shown now and then, to look alive: a creature's blink, an egg's wobble.
    public var alt: [String]? { (animations["blink"] ?? animations["wobble"])?.first }

    /// The petted face. An egg has none: it is shaken instead.
    public var happy: [String]? { animations["pet"]?.first }

    public var hasAltFrame: Bool { alt != nil }
}

public struct PixelBox: Hashable, Sendable {
    public var x: Int
    public var y: Int
    public var w: Int
    public var h: Int

    public init(x: Int, y: Int, w: Int, h: Int) { self.x = x; self.y = y; self.w = w; self.h = h }
}

public enum Sprites {
    /// The characters a row may use, each naming its index in the palette.
    public static let alphabet = Array("0123456789abcdefghijklmnopqrstuvwxyz")

    /// In the order art/creatures/animations.json lists them, which is also the album's order:
    /// `speciesOrder`, generated from it, archived pets included.
    public static var speciesIds: [String] { speciesOrder }

    /// The sprite for a species at a stage. An unknown species gives the mystery egg.
    public static func sprite(_ species: String?, _ stage: Stage) -> Sprite {
        guard let species, let set = creatures[species] else { return mysteryEgg }
        return set[stage] ?? set[.egg] ?? mysteryEgg
    }

    /// Shown before an egg is opened, and as the app's face before anything is pinned.
    /// The plainest of the four eggs, so it reads as "unknown".
    public static var mysteryEgg: Sprite { creatures["inky"]![.egg]! }

    /// The drawn pixels of a frame, ignoring any transparent margin.
    public static func contentBox(_ rows: [String], w: Int, h: Int) -> PixelBox {
        var x0 = w, y0 = h, x1 = -1, y1 = -1
        for (y, row) in rows.enumerated() {
            for (x, ch) in row.enumerated() where ch != "." {
                x0 = min(x0, x); x1 = max(x1, x)
                y0 = min(y0, y); y1 = max(y1, y)
            }
        }
        if x1 < 0 { return PixelBox(x: 0, y: 0, w: w, h: h) }
        return PixelBox(x: x0, y: y0, w: x1 - x0 + 1, h: y1 - y0 + 1)
    }

    /// Where a heart appears when you pet a creature: the middle of the top of what it
    /// draws, in the sprite's own pixels. Always measured on the still frame, so the heart
    /// does not twitch with a blink, and on whole pixels — a centre between two pixels is
    /// rounded right, as the hand-measured table this replaced did. A lopsided pet's art says
    /// where its head is (`headX`).
    public static func headAnchor(_ sprite: Sprite) -> (x: Int, y: Int) {
        let box = contentBox(sprite.rows, w: sprite.w, h: sprite.h)
        let centre = Double(box.x) + Double(box.w - 1) / 2
        return (sprite.headX ?? Int((centre).rounded(.toNearestOrAwayFromZero)), box.y)
    }

    /// The middle of its head from the left, not rounded to a pixel: where the pointer over the
    /// pet on show goes.
    public static func headMiddle(_ sprite: Sprite) -> Double {
        if let x = sprite.headX { return Double(x) + 0.5 }
        let box = contentBox(sprite.rows, w: sprite.w, h: sprite.h)
        return Double(box.x) + Double(box.w) / 2
    }
}
