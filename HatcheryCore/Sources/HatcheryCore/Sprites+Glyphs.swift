// The glyphs: the star that stands for a completed task, and the "+1" that rides with it.
// Drawn in "currentColor", so each takes the colour of whatever it is drawn in, and small
// enough to write by hand. The creatures are drawn in art/ instead (Sprites+Creatures.swift).

extension Sprites {
    /// The star that stands for a completed task.
    public static let star = Sprite(
        w: 9,
        h: 9,
        palette: ["currentColor"],
        rows: [
            "....0....",
            "...000...",
            "...000...",
            "000000000",
            ".0000000.",
            "..00000..",
            "..00.00..",
            ".00...00.",
            ".0.....0.",
        ]
    )

    /// The same star drawn small, rather than scaled by a fraction.
    public static let starSmall = Sprite(
        w: 7,
        h: 7,
        palette: ["currentColor"],
        rows: [
            "...0...",
            "..000..",
            "0000000",
            ".00000.",
            "..000..",
            ".00.00.",
            ".0...0.",
        ]
    )

    /// A pet's rarity, as one to three of these: one for Common, two for Rare, three for
    /// Legendary. A twinkle rather than the star, which already means "a task done".
    public static let sparkle = Sprite(
        w: 7,
        h: 7,
        palette: ["currentColor"],
        rows: [
            "...0...",
            "...0...",
            "..000..",
            "0000000",
            "..000..",
            "...0...",
            "...0...",
        ]
    )

    /// "+1", drawn rather than typeset, to ride with a flying star.
    public static let plusOne = Sprite(
        w: 7,
        h: 5,
        palette: ["currentColor"],
        rows: [
            ".....0.",
            ".0..00.",
            "000..0.",
            ".0...0.",
            "....000",
        ]
    )
}
