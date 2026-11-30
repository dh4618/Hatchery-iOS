// Pixel art as data: a palette plus one string per row, where a character indexes the
// palette and "." is transparent, in three frames against that one palette.
//
//   rows   open      · an egg: still
//   alt    blink     · an egg: nudged a pixel one way
//   happy  ^^ and a blush, for when you pet it · an egg: nudged the other way
//
// The drawings themselves are in Sprites+Data.swift — first generated from the web
// prototype's pixels.js, and now the one place the art lives.

public struct Sprite: Hashable, Sendable {
    public var w: Int
    public var h: Int
    /// "#RRGGBB" for creatures. Furniture uses "currentColor": the colour of whatever it
    /// is drawn in, so one star serves every theme.
    public var palette: [String]
    public var rows: [String]
    public var alt: [String]?
    public var happy: [String]?

    public init(w: Int, h: Int, palette: [String], rows: [String], alt: [String]? = nil, happy: [String]? = nil) {
        self.w = w; self.h = h; self.palette = palette; self.rows = rows; self.alt = alt; self.happy = happy
    }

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

    /// In sprite-sheet order, which is also the album's order.
    public static let speciesIds = ["fox", "frog", "cat", "inky"]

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
    /// rounded right, as the hand-measured table this replaced did.
    public static func headAnchor(_ sprite: Sprite) -> (x: Int, y: Int) {
        let box = contentBox(sprite.rows, w: sprite.w, h: sprite.h)
        let centre = Double(box.x) + Double(box.w - 1) / 2
        return (Int((centre).rounded(.toNearestOrAwayFromZero)), box.y)
    }
}
